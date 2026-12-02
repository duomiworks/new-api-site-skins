#!/usr/bin/env python3
"""前端发布清单、离线完整性校验及跨 macOS/Linux 的构建互斥锁。"""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import time
from datetime import datetime, timezone


def sha256(path):
    digest = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(block)
    return digest.hexdigest()


def inventory(directory):
    root = Path(directory)
    files = {}
    for path in sorted(root.rglob('*')):
        if path.is_symlink():
            raise ValueError('产物不允许包含符号链接')
        if path.is_file() and path != root / '.build-meta':
            files[path.relative_to(root).as_posix()] = sha256(path)
    if 'index.html' not in files or not any(p.startswith('static/') for p in files):
        raise ValueError('产物缺少 index.html 或 static/ 文件')
    return files


def validate_inputs(inputs):
    required = {'tag', 'upstream_commit', 'patch_sha256', 'build_image',
                'build_image_digest', 'lockfile_sha256', 'recipe_sha256'}
    if not isinstance(inputs, dict) or set(inputs) != required:
        raise ValueError('构建输入字段与 schema 不一致')
    if any(not isinstance(v, str) or not v for v in inputs.values()):
        raise ValueError('构建输入不能为空')
    if not re.fullmatch(r'[0-9a-f]{40}', inputs['upstream_commit']):
        raise ValueError('上游提交格式错误')
    for key in ('patch_sha256', 'lockfile_sha256', 'recipe_sha256'):
        if not re.fullmatch(r'[0-9a-f]{64}', inputs[key]):
            raise ValueError('SHA-256 格式错误')
    if not re.fullmatch(r'sha256:[0-9a-f]{64}', inputs['build_image_digest']):
        raise ValueError('构建镜像必须固定摘要')
    if (not re.fullmatch(r'.+@sha256:[0-9a-f]{64}', inputs['build_image'])
            or not inputs['build_image'].endswith('@' + inputs['build_image_digest'])):
        raise ValueError('构建镜像与摘要不一致')


def verify(directory, expected=None, require_checks=True):
    root = Path(directory)
    if root.is_symlink() or (root / '.build-meta').is_symlink():
        raise ValueError('产物或清单不允许使用符号链接')
    meta = json.loads((root / '.build-meta').read_text())
    if (set(meta) != {'schema_version', 'inputs', 'checks', 'built_at', 'files'}
            or type(meta['schema_version']) is not int or meta['schema_version'] != 1):
        raise ValueError('发布清单版本或字段不匹配')
    validate_inputs(meta['inputs'])
    if expected is not None and meta['inputs'] != expected:
        raise ValueError('构建输入已变化')
    checks = meta['checks']
    if (not isinstance(checks, dict) or set(checks) != {'typecheck', 'theme_tests'}
            or any(v not in ('passed', 'skipped') for v in checks.values())):
        raise ValueError('检查状态无效')
    if require_checks and any(v != 'passed' for v in checks.values()):
        raise ValueError('产物跳过了检查，正常命令不可复用')
    if not isinstance(meta['built_at'], str) or not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ', meta['built_at']):
        raise ValueError('构建时间格式错误')
    if not isinstance(meta['files'], dict) or inventory(root) != meta['files']:
        raise ValueError('逐文件 SHA-256 或文件清单不匹配')
    return meta


def publish(source, destination):
    """同文件系统暂存后替换；调用者必须持有构建锁。"""
    source, destination = Path(source), Path(destination)
    if destination.is_symlink():
        raise ValueError('输出目录不可为符号链接')
    if destination.exists() and not ((destination / 'index.html').is_file() or (destination / 'static').is_dir()):
        raise ValueError('输出目录已存在且不像前端产物，拒绝替换')
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.site-theme-publish-', dir=destination.parent) as temp:
        stage, backup = Path(temp) / 'dist', Path(temp) / 'old'
        shutil.copytree(source, stage)
        verify(stage, require_checks=False)
        if destination.exists():
            destination.rename(backup)
        try:
            stage.rename(destination)
        except OSError:
            if backup.exists():
                backup.rename(destination)
            raise


def lock_run(lock_path, command):
    path = Path(lock_path).resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    # 锁文件不能删除：删除后会让后继任务锁到不同 inode。
    fd = os.open(path, os.O_CREAT | os.O_RDWR, 0o600)
    deadline = time.monotonic() + 1800
    announced = False
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            if not announced:
                print('[INFO] 等待前端构建互斥锁', flush=True)
                announced = True
            if time.monotonic() >= deadline:
                raise ValueError('等待构建锁超过 30 分钟')
            time.sleep(0.1)
    os.set_inheritable(fd, True)
    os.environ['_SITE_THEME_BUILD_LOCK'] = str(path)
    os.execvp(command[0], command)


def main(args):
    action, *args = args
    if action == 'lock-run':
        lock_run(args[0], args[1:])
    elif action == 'inputs':
        tag, commit, patch, image, lock, script = args
        recipe = hashlib.sha256()
        for path in (Path(script), Path(__file__), Path(__file__).with_name('schema.json')):
            recipe.update(path.read_bytes())
        inputs = dict(tag=tag, upstream_commit=commit, patch_sha256=patch,
                      build_image=image, build_image_digest=image.rsplit('@', 1)[-1],
                      lockfile_sha256=lock, recipe_sha256=recipe.hexdigest())
        validate_inputs(inputs)
        print(json.dumps(inputs, sort_keys=True))
    elif action == 'write':
        directory, inputs, state = args
        meta = dict(schema_version=1, inputs=json.loads(inputs),
                    checks=dict(typecheck=state, theme_tests=state),
                    built_at=datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
                    files=inventory(directory))
        Path(directory, '.build-meta').write_text(json.dumps(meta, indent=2, sort_keys=True) + '\n')
        verify(directory, require_checks=False)
    elif action == 'verify':
        verify(args[0], json.loads(args[1]) if len(args) > 1 else None)
    elif action == 'publish':
        verify(args[0], require_checks=False)
        publish(*args)
    elif action == 'copy-verified':
        verify(args[0])
        publish(*args)
    else:
        raise ValueError('未知发布清单命令')


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (ValueError, OSError, TypeError, KeyError) as error:
        print(f'[ERROR] {error}', file=sys.stderr)
        sys.exit(1)
