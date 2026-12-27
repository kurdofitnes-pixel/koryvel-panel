# Koryvel Panel

Koryvel is a self-hosted, multi-protocol proxy and reseller management panel. It provides a single web interface for managing Xray servers, users, subscriptions, and reseller hierarchies on your own Linux server.

## Features

- **Multiple protocols:** VLESS, VMess, Trojan, and Shadowsocks.
- **Flexible transports:** Reality, WebSocket (WS), and gRPC, along with additional Xray transport options.
- **Reseller and quota management:** Resellers and sub-resellers with isolated access, traffic quotas, user limits, and expiration dates.
- **Subscription engine:** Customer subscription pages and subscription links in Base64, raw, and Clash formats, with customizable branding.
- **sanaeiv3 API compatibility:** Connect existing automation and sales bots through the compatible 3X-UI / sanaeiv3 API.
- **Multi-server management:** Manage local and remote nodes and connect existing 3X-UI or Marzban panels.
- **Security:** Randomized administration path, generated administrator credentials, CSRF protection, and optional two-factor authentication.
- **Multilingual interface:** English, Persian, Arabic, and Turkish.

## System requirements

| Requirement | Details |
| --- | --- |
| Operating system | Linux with systemd, glibc 2.38 or newer (Ubuntu 24.04+, Debian 13+, or equivalent) |
| Architecture | x86_64 / amd64 |
| Privileges | root or sudo |
| Memory | 512 MB minimum; 1 GB or more recommended |
| Disk | 1 GB of free space |
| Network | HTTPS access to GitHub for installation and updates |

The release contains a self-contained compiled executable. No separate Python installation is required.

## Installation

Run on a fresh server as root:

```bash
curl -fsSL https://raw.githubusercontent.com/kurdofitnes-pixel/koryvel-panel/main/install.sh | sudo bash
```

To choose a port:

```bash
curl -fsSL https://raw.githubusercontent.com/kurdofitnes-pixel/koryvel-panel/main/install.sh | sudo bash -s -- --port 2053
```

The installer downloads the latest release, verifies its SHA-256 checksum, and installs [Xray-core](https://github.com/XTLS/Xray-core) from the official XTLS releases if Xray is not already present. On first installation it generates a random administration path, a random port unless one is specified, and strong administrator credentials. Save these credentials and change the password after signing in.

Open the displayed panel port in your firewall. The installer does not change firewall rules. For production use, place the panel behind an HTTPS reverse proxy.

### Installation options

| Option | Description |
| --- | --- |
| `--port PORT` | Set the panel port during the first installation |
| `--public-host HOST` | Set the public IPv4 address or hostname |
| `--bind ADDRESS` | Set the listening IPv4 address; use `127.0.0.1` behind a local reverse proxy |
| `--update` | Update an existing installation while preserving its data |

To use HTTPS, set `KORYVEL_PUBLIC_URL=https://panel.example.com` during installation and configure your reverse proxy to forward requests to the panel. You can also edit `TP_PUBLIC_URL`, `TP_PUBLIC_BASE`, and `TP_COOKIE_SECURE` in `/etc/koryvel/panel.conf`, then run `sudo koryvel restart`.

## Verify a download manually

Download both assets from the [latest release](https://github.com/kurdofitnes-pixel/koryvel-panel/releases/latest), then run:

```bash
sha256sum -c SHA256SUMS.txt
```

Expected output:

```text
koryvel-panel-linux-amd64.tar.gz: OK
```

Do not extract or run the archive if verification fails.

## Management commands

| Command | Action |
| --- | --- |
| `sudo koryvel status` | Show service status |
| `sudo koryvel start` | Start the panel |
| `sudo koryvel stop` | Stop the panel |
| `sudo koryvel restart` | Restart the panel |
| `sudo koryvel update` | Download, verify, and install the latest release |
| `sudo koryvel info` | Show the panel URL and initial credentials |
| `sudo koryvel uninstall` | Remove the panel while keeping data and configuration |
| `sudo koryvel uninstall --purge` | Remove the panel and permanently delete its data and configuration |

View logs with `sudo journalctl -u koryvel.service -f`.

## Files

- `/opt/koryvel/` — compiled panel and web interface
- `/etc/koryvel/panel.conf` — configuration and encryption key (root only)
- `/var/lib/koryvel/` — panel database and data
- `/etc/systemd/system/koryvel.service` — systemd service

Keep a secure copy of both the database and the configuration file; stored credentials cannot be decrypted without the original encryption key.

## License

The installer and management scripts are available under the MIT License. The compiled panel releases are proprietary. See [LICENSE](LICENSE).

## Official channel

News and announcements: [@Koryvel](https://t.me/Koryvel)

---

<div dir="rtl" lang="fa">

## فارسی

**Koryvel** یک پنل مستقل و قابل نصب روی سرور شخصی برای مدیریت پروکسی‌های چندپروتکلی و نمایندگی‌ها است.

### امکانات

- پشتیبانی از VLESS، VMess، Trojan و Shadowsocks
- پشتیبانی از Reality، WebSocket و gRPC
- مدیریت نمایندگان و زیرنمایندگان، سهمیه ترافیک و تاریخ انقضا
- صفحه اشتراک مشتری و لینک‌های اشتراک با برند دلخواه
- سازگاری با API سنایی نسخه ۳ (sanaeiv3) برای اتصال ربات‌ها

### نصب

روی سرور لینوکس ۶۴ بیتی (x86_64) دارای systemd و glibc نسخه 2.38 یا جدیدتر (مانند Ubuntu 24.04 یا Debian 13)، دستور زیر را اجرا کنید:

```bash
curl -fsSL https://raw.githubusercontent.com/kurdofitnes-pixel/koryvel-panel/main/install.sh | sudo bash
```

نصب‌کننده پس از بررسی SHA-256، پنل را نصب می‌کند و مسیر مدیریت، پورت و اطلاعات ورود تصادفی می‌سازد. پورت پنل را در فایروال باز کنید و برای استفاده عملی از HTTPS استفاده کنید.

### دستورات مدیریت

- نمایش وضعیت: `sudo koryvel status`
- شروع، توقف و راه‌اندازی مجدد: `sudo koryvel start`، `sudo koryvel stop`، `sudo koryvel restart`
- به‌روزرسانی: `sudo koryvel update`
- نمایش آدرس و اطلاعات ورود: `sudo koryvel info`
- حذف پنل با حفظ اطلاعات: `sudo koryvel uninstall`

کانال رسمی: [@Koryvel](https://t.me/Koryvel)

</div>
