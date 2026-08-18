# 云服务器部署指南

本指南以 Ubuntu 24.04、域名 `nutri.example.com` 和单机 SQLite 为例。最终结构为：

- Nginx 托管 Flutter Web 静态文件；
- Nginx 将 `/api/` 反向代理到 `127.0.0.1:8787`；
- systemd 常驻运行 Node.js API；
- SQLite 位于 `/var/lib/nutri-agent/nutri-agent.sqlite`；
- 互联网只开放 SSH、HTTP 和 HTTPS，不直接开放 8787 端口。

## 1. 准备域名和服务器

将域名 A/AAAA 记录指向服务器，并在安全组或防火墙中仅开放：

- `22/tcp`：SSH；
- `80/tcp`：申请证书和 HTTP 跳转；
- `443/tcp`：正式访问。

建议至少准备 1 核 CPU、1 GB 内存和 10 GB 磁盘。1～2 个用户使用 SQLite 足够。

## 2. 安装运行环境

```bash
sudo apt update
sudo apt install -y git curl nginx sqlite3 certbot python3-certbot-nginx
curl -fsSL https://deb.nodesource.com/setup_24.x | sudo -E bash -
sudo apt install -y nodejs
node --version
npm --version
```

项目要求 Node.js 22.19 或更高版本，推荐使用当前 LTS。

## 3. 创建运行用户和目录

```bash
sudo useradd --system --home /opt/nutri-agent --shell /usr/sbin/nologin nutri-agent
sudo mkdir -p /opt/nutri-agent /var/lib/nutri-agent /var/www/nutri-agent
sudo chown -R nutri-agent:nutri-agent /opt/nutri-agent /var/lib/nutri-agent
```

克隆并构建 API：

```bash
sudo -u nutri-agent git clone https://github.com/ysich/nutri-agent.git /opt/nutri-agent
cd /opt/nutri-agent
sudo -u nutri-agent npm ci
sudo -u nutri-agent npm run build:api
```

## 4. 配置服务端环境变量

创建 `/etc/nutri-agent.env`：

```env
NODE_ENV=production
HOST=127.0.0.1
PORT=8787
DATABASE_PATH=/var/lib/nutri-agent/nutri-agent.sqlite
SESSION_DAYS=30

# 首次部署建议设置一个足够长的随机邀请码。
ALLOW_REGISTRATION=true
REGISTRATION_CODE=请替换为至少32位随机字符串

AI_PROVIDER=openai
AI_MODEL=gpt-4o-mini
OPENAI_API_KEY=你的OpenAI密钥
AGENT_DISABLED=false
```

保护配置文件：

```bash
sudo chown root:nutri-agent /etc/nutri-agent.env
sudo chmod 640 /etc/nutri-agent.env
```

若暂时不使用 AI，将 `AGENT_DISABLED=true`，同时可以删除 `OPENAI_API_KEY`。

## 5. 配置 systemd

创建 `/etc/systemd/system/nutri-agent.service`：

```ini
[Unit]
Description=Nutri Agent API
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=nutri-agent
Group=nutri-agent
WorkingDirectory=/opt/nutri-agent
EnvironmentFile=/etc/nutri-agent.env
ExecStart=/usr/bin/node /opt/nutri-agent/apps/api/dist/index.js
Restart=on-failure
RestartSec=5
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/lib/nutri-agent

[Install]
WantedBy=multi-user.target
```

启动并检查：

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now nutri-agent
sudo systemctl status nutri-agent
curl http://127.0.0.1:8787/health
sudo journalctl -u nutri-agent -n 100 --no-pager
```

## 6. 构建并上传 Flutter Web

推荐在已经安装 Flutter 的开发电脑上构建：

```powershell
cd F:\Project\nutri-agent\apps\mobile
flutter pub get
flutter build web --release --dart-define=AGENT_API_URL=https://nutri.example.com/api
```

将 `apps/mobile/build/web` 中的全部文件上传到服务器 `/var/www/nutri-agent`。例如：

```bash
rsync -av --delete apps/mobile/build/web/ root@服务器IP:/var/www/nutri-agent/
```

## 7. 配置 Nginx

创建 `/etc/nginx/conf.d/nutri-agent-rate-limit.conf`：

```nginx
limit_req_zone $binary_remote_addr zone=nutri_auth:10m rate=10r/m;
```

创建 `/etc/nginx/sites-available/nutri-agent`：

```nginx
server {
    listen 80;
    listen [::]:80;
    server_name nutri.example.com;

    root /var/www/nutri-agent;
    index index.html;
    client_max_body_size 12m;

    location /api/v1/auth/ {
        limit_req zone=nutri_auth burst=5 nodelay;
        proxy_pass http://127.0.0.1:8787/v1/auth/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }

    location /api/ {
        proxy_pass http://127.0.0.1:8787/;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 120s;
    }

    location / {
        try_files $uri $uri/ /index.html;
    }
}
```

启用站点并申请 HTTPS 证书：

```bash
sudo ln -s /etc/nginx/sites-available/nutri-agent /etc/nginx/sites-enabled/nutri-agent
sudo nginx -t
sudo systemctl reload nginx
sudo certbot --nginx -d nutri.example.com
```

验证：

```bash
curl https://nutri.example.com/api/health
```

## 8. 创建账号后关闭注册

用浏览器打开站点，输入 `.env` 中的注册邀请码并创建所需账号。账号创建完成后修改：

```env
ALLOW_REGISTRATION=false
```

然后重启：

```bash
sudo systemctl restart nutri-agent
```

登录仍然可用，但服务器会拒绝创建新账号。

## 9. 备份和恢复 SQLite

创建备份目录：

```bash
sudo mkdir -p /var/backups/nutri-agent
sudo chmod 700 /var/backups/nutri-agent
```

在线一致性备份：

```bash
sudo sqlite3 /var/lib/nutri-agent/nutri-agent.sqlite ".backup '/var/backups/nutri-agent/nutri-agent-backup.sqlite'"
```

建议每天自动备份，并把备份复制到另一台机器或对象存储。不要只备份在同一块云盘上。

恢复时先停止 API：

```bash
sudo systemctl stop nutri-agent
sudo rm -f /var/lib/nutri-agent/nutri-agent.sqlite-wal /var/lib/nutri-agent/nutri-agent.sqlite-shm
sudo cp /var/backups/nutri-agent/nutri-agent-backup.sqlite /var/lib/nutri-agent/nutri-agent.sqlite
sudo chown nutri-agent:nutri-agent /var/lib/nutri-agent/nutri-agent.sqlite
sudo systemctl start nutri-agent
```

## 10. 更新版本

```bash
cd /opt/nutri-agent
sudo -u nutri-agent git pull --ff-only
sudo -u nutri-agent npm ci
sudo -u nutri-agent npm run build:api
sudo systemctl restart nutri-agent
```

如 Flutter 客户端有变化，重新构建并上传 `build/web`。更新前应先备份 SQLite。
