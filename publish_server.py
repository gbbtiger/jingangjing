#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
一键发布静态站点到 8.130.53.233 的 /home/jgj，并通过服务器上的 nginx 在 6789 端口提供访问。

首次使用需要把 ~/.ssh/jgj_deploy_ed25519.pub 加入服务器 root 的 authorized_keys。
发布时只上传 index.html、css/、js/ 三个站点资源，不会上传脚本、备份或 .git。
"""

from __future__ import annotations

import argparse
import base64
import getpass
import hashlib
import posixpath
import shlex
import sys
import time
import urllib.parse
import urllib.request
import warnings
from pathlib import Path

warnings.filterwarnings('ignore', message='.*Blowfish.*')

try:
    import paramiko
except ImportError:
    print('缺少 Paramiko。请先执行：python -m pip install paramiko', file=sys.stderr)
    sys.exit(1)

DEFAULT_HOST = '8.130.53.233'
DEFAULT_SSH_PORT = 22
DEFAULT_WEB_PORT = 6789
DEFAULT_USER = 'root'
DEFAULT_REMOTE_DIR = '/home/jgj'
DEFAULT_KEY = Path.home() / '.ssh' / 'jgj_deploy_ed25519'

NGINX_BIN = '/usr/local/nginx/sbin/nginx'
NGINX_MAIN = '/usr/local/nginx/conf/nginx.conf'
NGINX_SITE = '/usr/local/nginx/conf/jgj.conf'
NGINX_LOGS = '/usr/local/nginx/logs'

SITE_ITEMS = ['index.html', 'css', 'js']
REQUIRED_FILES = ['index.html', 'css/style.css', 'js/app.js', 'js/data.js']


def step(message: str) -> None:
    print('\n==> ' + message, flush=True)


def info(message: str) -> None:
    print(message, flush=True)


def fail(message: str, code: int = 1) -> None:
    print('\n发布失败：' + message, file=sys.stderr, flush=True)
    raise SystemExit(code)


def collect_local_files(root: Path) -> list:
    missing = [name for name in REQUIRED_FILES if not (root / name).is_file()]
    if missing:
        fail('本地项目缺少必要文件：' + ', '.join(missing))

    entries = []
    seen = set()
    for item in SITE_ITEMS:
        path = root / item
        if not path.exists():
            continue
        if path.is_file():
            entries.append((item, path))
            seen.add(item)
            continue
        for file_path in sorted(path.rglob('*')):
            if not file_path.is_file():
                continue
            rel = file_path.relative_to(root)
            if any(part.startswith('.') or part in ('Thumbs.db', 'desktop.ini') for part in rel.parts):
                continue
            rel_name = rel.as_posix()
            if rel_name in seen:
                continue
            entries.append((rel_name, file_path))
            seen.add(rel_name)
    return entries


def connect(args) -> 'paramiko.SSHClient':
    client = paramiko.SSHClient()
    client.load_system_host_keys()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())

    key_path = Path(args.key).expanduser() if args.key else DEFAULT_KEY
    kwargs = dict(
        hostname=args.host,
        port=args.ssh_port,
        username=args.user,
        timeout=20,
        banner_timeout=20,
        auth_timeout=20,
        look_for_keys=False,
        allow_agent=False,
    )
    if key_path.is_file():
        info(f'使用 SSH 密钥：{key_path}')
        kwargs['key_filename'] = str(key_path)
    else:
        info('未找到部署密钥，改用密码登录（密码不会保存）。')
        kwargs['password'] = getpass.getpass(f'{args.user}@{args.host} 的 SSH 密码：')

    try:
        client.connect(**kwargs)
    except paramiko.AuthenticationException:
        fail(f'SSH 认证失败。请确认公钥已加入服务器 {args.user} 账号，或用 --key 指定私钥。')
    except Exception as exc:  # noqa: BLE001 - show the underlying connection reason
        fail(f'无法连接 {args.host}:{args.ssh_port}：{exc}')
    return client


def run(
    client,
    command: str,
    *,
    check: bool = True,
    stdin_data: str = None,
    timeout: int = 120,
    quiet: bool = False,
):
    stdin, stdout, stderr = client.exec_command(command, timeout=timeout)
    if stdin_data is not None:
        stdin.write(stdin_data)
        stdin.flush()
        stdin.channel.shutdown_write()

    out = stdout.read().decode('utf-8', 'replace')
    err = stderr.read().decode('utf-8', 'replace')
    code = stdout.channel.recv_exit_status()

    if not quiet:
        if out.strip():
            print(out.rstrip(), flush=True)
        if err.strip():
            print(err.rstrip(), file=sys.stderr, flush=True)

    if check and code != 0:
        raise RuntimeError('远程命令失败 (exit %d)：%s\n%s' % (code, command[:160], err.strip()))
    return code, out, err


def run_script(client, script: str, *, check: bool = True, timeout: int = 180, quiet: bool = False):
    return run(client, 'bash -s', check=check, stdin_data=script, timeout=timeout, quiet=quiet)


def cleanup_remote(client, args) -> None:
    """Stop the legacy hung python http.server and move the old site folder out of the web root."""
    remote = shlex.quote(args.remote_dir.rstrip('/') or '/')
    port = args.web_port
    script = f"""set -e
PORT={port}
REMOTE={remote}

pids=$(ss -ltnp 2>/dev/null | grep -E ":${{PORT}}[[:space:]]" | grep -o 'pid=[0-9]*' | cut -d= -f2 | sort -u || true)
for pid in $pids; do
    cmd=$(tr '\\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)
    case "$cmd" in
        *nginx*) continue ;;
    esac
    cwd=$(readlink -f "/proc/$pid/cwd" 2>/dev/null || true)
    case "$cmd" in
        *"http.server $PORT"*|*"SimpleHTTPServer $PORT"*)
            case "$cwd" in
                "$REMOTE"|"$REMOTE"/*) ;;
                *) echo "PORT_CONFLICT_UNSAFE:$pid:$cmd:$cwd"; exit 31 ;;
            esac
            kill "$pid" 2>/dev/null || true
            sleep 1
            kill -9 "$pid" 2>/dev/null || true
            echo "STOPPED_LEGACY_PYTHON:$pid"
            ;;
        *) echo "PORT_CONFLICT:$pid:$cmd"; exit 30 ;;
    esac
done

# 旧版本站点位于 /home/jgj/jgj，把它移到 web 根目录之外保留，不删除。
if [ -d "$REMOTE/jgj" ] && [ -f "$REMOTE/jgj/index.html" ] && [ -f "$REMOTE/jgj/convert_data.py" ]; then
    backup="${{REMOTE}}.legacy-$(date +%Y%m%d-%H%M%S)"
    mv "$REMOTE/jgj" "$backup"
    echo "LEGACY_MOVED:$backup"
fi
exit 0
"""
    code, out, err = run_script(client, script, check=False, timeout=60)
    if code != 0:
        if 'PORT_CONFLICT' in out or 'PORT_CONFLICT' in err:
            fail(f'服务器 {args.web_port} 端口被其他程序占用，未做任何替换。详情见上方输出。')
        fail('清理旧服务或备份旧站点失败，详情见上方输出。')


def upload_site(client, args, files) -> None:
    remote = args.remote_dir.rstrip('/') or '/'
    stage = posixpath.join(remote, '.publish-stage')
    q = shlex.quote

    dirs = sorted({posixpath.dirname(rel) for rel, _ in files if posixpath.dirname(rel)})
    prepare = ['set -e', f'mkdir -p {q(remote)}', f'chmod 755 {q(remote)}', f'rm -rf {q(stage)}', f'mkdir -p {q(stage)}']
    for directory in dirs:
        prepare.append(f'mkdir -p {q(posixpath.join(stage, directory))}')
    run_script(client, '\n'.join(prepare) + '\n', timeout=60, quiet=True)

    sftp = client.open_sftp()
    try:
        for rel, local_path in files:
            sftp.put(str(local_path), posixpath.join(stage, rel))
    finally:
        sftp.close()

    install = ['set -e', f'REMOTE={q(remote)}', f'STAGE={q(stage)}']
    for rel, _ in files:
        dest = posixpath.join(remote, rel)
        install.append(f'mkdir -p {q(posixpath.dirname(dest))}')
        install.append(f'mv -f {q(posixpath.join(stage, rel))} {q(dest)}')
    install.append(f'rm -rf {q(stage)}')

    dir_list = [remote] + sorted({posixpath.dirname(posixpath.join(remote, rel)) for rel, _ in files})
    install.append('chmod 755 ' + ' '.join(q(d) for d in dir_list))
    install.append('chmod 644 ' + ' '.join(q(posixpath.join(remote, rel)) for rel, _ in files))
    install.append('echo FILES_INSTALLED')
    code, out, err = run_script(client, '\n'.join(install) + '\n', check=False, timeout=60)
    if code != 0:
        fail('上传或安装网站文件失败，详情见上方输出。')


def nginx_site_config(args) -> str:
    return f"""# Managed by publish_server.py - static site for {args.remote_dir}
server {{
    listen {args.web_port};
    server_name {args.host};
    root {args.remote_dir};
    index index.html;
    charset utf-8;

    # 限制慢连接占用时间，避免单个连接长期悬挂
    client_header_timeout 10s;
    client_body_timeout 10s;
    send_timeout 30s;
    keepalive_timeout 30s;

    access_log {NGINX_LOGS}/jgj.access.log;
    error_log {NGINX_LOGS}/jgj.error.log warn;

    location / {{
        try_files $uri $uri/ =404;
    }}

    # 这个 nginx 编译时没有 PCRE，不能用正则 location；用前缀拦截常见敏感路径
    location ^~ /.git {{ deny all; }}
    location ^~ /.svn {{ deny all; }}
    location ^~ /.ssh {{ deny all; }}
    location ^~ /.env {{ deny all; }}
    location ^~ /.publish-stage {{ deny all; }}
}}
"""


def ensure_nginx(client, args) -> None:
    config_text = nginx_site_config(args)
    config_b64 = base64.b64encode(config_text.encode('utf-8')).decode('ascii')
    script = f"""set -e
MAIN={shlex.quote(NGINX_MAIN)}
SITE={shlex.quote(NGINX_SITE)}
NGINX_BIN={shlex.quote(NGINX_BIN)}

tmp_conf="/tmp/jgj-nginx-site-$$.conf"
echo {config_b64} | base64 -d > "$tmp_conf"
HAD_SITE=0
if [ -f "$SITE" ]; then
    cp -a "$SITE" "/tmp/jgj-nginx-site-backup-$$.conf"
    HAD_SITE=1
fi
if [ ! -f "$SITE" ] || ! cmp -s "$tmp_conf" "$SITE"; then
    cp -f "$tmp_conf" "$SITE"
    echo "SITE_CONF_UPDATED"
fi
rm -f "$tmp_conf"

MAIN_CHANGED=0
if ! grep -Fq "$SITE" "$MAIN"; then
    [ -f "$MAIN.before-jgj" ] || cp -a "$MAIN" "$MAIN.before-jgj"
    tmp_main="$MAIN.jgj-tmp-$$"
    if ! awk 'BEGIN{{done=0}} {{print}} !done && $0 ~ /^[[:space:]]*http[[:space:]]*\\{{/ {{print "    include {NGINX_SITE};"; done=1}} END{{if(!done) exit 1}}' "$MAIN" > "$tmp_main"; then
        rm -f "$tmp_main"
        echo "NO_HTTP_BLOCK"
        exit 40
    fi
    mv -f "$tmp_main" "$MAIN"
    MAIN_CHANGED=1
    echo "NGINX_INCLUDE_ADDED"
fi

if ! "$NGINX_BIN" -t; then
    if [ "$HAD_SITE" = 1 ]; then
        cp -a "/tmp/jgj-nginx-site-backup-$$.conf" "$SITE"
    else
        rm -f "$SITE"
    fi
    if [ "$MAIN_CHANGED" = 1 ] && [ -f "$MAIN.before-jgj" ]; then
        cp -a "$MAIN.before-jgj" "$MAIN"
    fi
    rm -f "/tmp/jgj-nginx-site-backup-$$.conf"
    echo "NGINX_TEST_FAILED"
    exit 41
fi
rm -f "/tmp/jgj-nginx-site-backup-$$.conf"

PID_FILE={shlex.quote(NGINX_LOGS)}/nginx.pid
if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    "$NGINX_BIN" -s reload
else
    "$NGINX_BIN"
fi
for i in $(seq 1 30); do
    if ss -ltnp 2>/dev/null | grep -E ":{args.web_port}[[:space:]]" | grep -q 'nginx'; then
        echo "NGINX_LISTENING:{args.web_port}"
        exit 0
    fi
    sleep 0.5
done
echo "NGINX_NOT_LISTENING:{args.web_port}"
ss -ltnp 2>/dev/null | grep -E ":{args.web_port}[[:space:]]" || true
tail -n 20 {shlex.quote(NGINX_LOGS)}/error.log 2>/dev/null || true
exit 42
"""
    code, out, err = run_script(client, script, check=False, timeout=120)
    if code != 0:
        fail('nginx 配置校验或重载失败。原配置已尽量回滚，详情见上方输出。')


def verify_site(client, args, files) -> None:
    remote_port = args.web_port
    remote_script = f"""set -e
code=$(curl -s -o /dev/null -w '%{{http_code}}' --max-time 10 http://127.0.0.1:{remote_port}/ || true)
echo "REMOTE_HTTP=$code"
"""
    run_script(client, remote_script, check=False, timeout=30)

    base_url = f'http://{args.host}:{args.web_port}/'
    expected = {rel: hashlib.sha256(path.read_bytes()).hexdigest() for rel, path in files}
    last_error = None

    for attempt in range(1, 9):
        try:
            all_ok = True
            for rel, digest in expected.items():
                url = base_url + urllib.parse.quote(rel) + '?v=' + str(int(time.time() * 1000))
                request = urllib.request.Request(url, headers={'Cache-Control': 'no-cache'})
                with urllib.request.urlopen(request, timeout=10) as response:
                    body = response.read()
                    if response.status != 200:
                        raise RuntimeError(f'{rel} 返回 HTTP {response.status}')
                    if hashlib.sha256(body).hexdigest() != digest:
                        raise RuntimeError(f'{rel} 内容与本地文件不一致')
            if all_ok:
                info(f'外网访问验证通过（{len(expected)} 个文件哈希一致）')
                return
        except Exception as exc:  # noqa: BLE001 - retry transient first-bind errors
            last_error = exc
            if attempt < 8:
                time.sleep(2)

    fail(f'外网访问 {base_url} 验证失败：{last_error}')


def build_parser():
    parser = argparse.ArgumentParser(
        description='一键发布静态站点到服务器 8.130.53.233 的 /home/jgj，通过 nginx 在 6789 端口访问。'
    )
    parser.add_argument('--host', default=DEFAULT_HOST, help=f'服务器地址（默认 {DEFAULT_HOST}）')
    parser.add_argument('--ssh-port', type=int, default=DEFAULT_SSH_PORT, help=f'SSH 端口（默认 {DEFAULT_SSH_PORT}）')
    parser.add_argument('--web-port', type=int, default=DEFAULT_WEB_PORT, help=f'网站端口（默认 {DEFAULT_WEB_PORT}）')
    parser.add_argument('--user', default=DEFAULT_USER, help=f'SSH 用户名（默认 {DEFAULT_USER}，需要 root 权限）')
    parser.add_argument('--remote-dir', default=DEFAULT_REMOTE_DIR, help=f'服务器网站根目录（默认 {DEFAULT_REMOTE_DIR}）')
    parser.add_argument('--key', default='', help=f'SSH 私钥路径（默认 {DEFAULT_KEY}）')
    return parser


def main() -> None:
    args = build_parser().parse_args()
    if not args.remote_dir.startswith('/') or ' ' in args.remote_dir or "'" in args.remote_dir:
        fail('--remote-dir 必须是以 / 开头且不含空格、单引号的绝对路径。')
    if not 1 <= args.web_port <= 65535:
        fail('--web-port 必须是 1 到 65535 之间的端口。')

    root = Path(__file__).resolve().parent
    files = collect_local_files(root)

    step(f'连接 {args.user}@{args.host}:{args.ssh_port}')
    client = connect(args)
    try:
        _, uid, _ = run(client, 'id -u', quiet=True)
        if uid.strip() != '0':
            fail('当前 SSH 账号不是 root。nginx 配置需要 root 权限，请用 root 账号发布。')

        code, out, _ = run(client, f'test -x {shlex.quote(NGINX_BIN)} && echo yes', check=False, quiet=True)
        if code != 0 or 'yes' not in out:
            fail(f'服务器上没有找到 {NGINX_BIN}，无法配置 6789 站点。')

        step('检查并清理 6789 端口上的旧服务')
        cleanup_remote(client, args)

        step(f'上传网站文件到 {args.remote_dir}')
        upload_site(client, args, files)
        for rel, path in files:
            info(f'  {rel}  ({path.stat().st_size} bytes)')

        step('配置并重载 nginx')
        ensure_nginx(client, args)

        step('验证网站访问')
        verify_site(client, args, files)

        info(f'\n发布成功：http://{args.host}:{args.web_port}/')
    finally:
        client.close()


if __name__ == '__main__':
    main()
