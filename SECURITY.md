# Security Policy

## Supported versions

Security fixes are provided for the latest Koryvel release. Update with `sudo koryvel update`.

## Reporting a vulnerability

Please report security vulnerabilities privately through **Security → Report a vulnerability** on this GitHub repository, if private vulnerability reporting is enabled. Do not open a public issue containing exploit details, credentials, subscription links, or customer data.

Include the affected version, a description of the issue, and steps to reproduce it. We aim to acknowledge reports within five business days and will coordinate disclosure after a fix is available.

## Deployment recommendations

- Use HTTPS through a reverse proxy and set `TP_COOKIE_SECURE=1`.
- Change the initial administrator password and enable two-factor authentication.
- Restrict firewall access to the ports you need.
- Protect `/etc/koryvel` and `/var/lib/koryvel`; they contain sensitive configuration and data.
- Verify release downloads against the published `SHA256SUMS.txt`.
