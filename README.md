
# dperson-openvpn-client-longpass

Drop-in replacement for [`dperson/openvpn-client`](https://github.com/dperson/openvpn-client) that accepts **usernames/passwords longer than 127 characters**, up to about 1,600 (see [Password length](#password-length)).  
Runs Alpine’s or Debian’s own OpenVPN package, which already accepts long passwords, with the original `openvpn.sh` UX, and is rebuilt every night that a security update is available.

### Why would I need this?

You might need passwords longer than 127 characters if you’re using a VPN provider or identity system that relies on **tokens** (often JWTs from SAML or OIDC logins) instead of static credentials.  
Cases include:

- [**1NCE IoT VPN service**](https://help.1nce.com/dev-hub/docs/vpn-service-features-limitations#vpn-client-password-length) – issues JWTs as client credentials (confirmed to work with this image)  
- **Microsoft Azure VPN (OpenVPN protocol)** – Azure AD tokens often exceed 127 chars  
- **Google Cloud integrations** with OpenVPN through OIDC/IAP  
- **Okta, Auth0, Keycloak, ADFS, PingIdentity, etc.** when hooked into OpenVPN  
- **OpenVPN Access Server** configured with SAML/OIDC (e.g. Google Workspace, Azure AD)  
- **Enterprise VPNs** that integrate with external IdPs

This image only lifts the limit on the client side: the token must also fit in about 1,600 characters, and your provider’s server must accept a password that long. Except for 1NCE, the cases above haven’t been tested with this image.

**AWS Client VPN with SAML federation won’t work:** it sends the whole SAML response, several kilobytes long, as the password, and AWS’s own client carries it with a modified OpenVPN protocol. No stock OpenVPN client can connect that way, this one included.

If your provider is giving you an `AUTH_FAILED` and your credentials look like a long block of base64 or JWT (`eyJhbGciOi...`), you’re very likely hitting the 127-character limit of older OpenVPN builds such as `dperson/openvpn-client`’s.

### Nightly build if there's an upgrade from upstream

Every night, a Github action (based on [`utkuozdemir/dperson-openvpn-client`](https://github.com/utkuozdemir/dperson-openvpn-client)) **checks for a new base image, a new `openvpn` version, or an update to any other package in the image**. If there is one, it builds a new image with the latest versions, tests it, and publishes it. This ensures that we're always up to date and **avoid any known security vulnerabilities** without any manual intervention.
A nightly rebuild can only ship what the distribution has already published, though — the [July 2026 case study](#case-study-debian-vs-alpine-security-response-july-2026) shows what that looks like when a distribution is slow.

---

## Available Variants

We now publish **two flavors** of this image:

- **Alpine-based (~19MB)**  
  `ghcr.io/gfk/dperson-openvpn-client-longpass-alpine:latest`  
  Runs [Alpine’s `openvpn` package](https://pkgs.alpinelinux.org/packages?name=openvpn) from the current stable release.  
  Best choice if you want a **smaller footprint** and faster startup, a more recent openvpn version, with a minimal busybox environment.  
  Be aware that Alpine security fixes can take noticeably longer to land than Debian’s — see the [July 2026 case study](#case-study-debian-vs-alpine-security-response-july-2026).

- **Debian-based (~119MB)**  
  `ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest`  
  Runs [Debian’s `openvpn` package](https://tracker.debian.org/pkg/openvpn) from the current stable release, security updates included.  
  Best choice if you prefer Debian’s packaging, stability, [more frequent and systematic security updates](#case-study-debian-vs-alpine-security-response-july-2026), or want to modify the setup.

Both versions behave identically from the user’s perspective — the only difference is the underlying base distribution and package source.

---

## Case study: Debian vs Alpine security response (July 2026)

### The vulnerabilities

On **1 July 2026** the OpenVPN project announced
[2.6.21](https://github.com/OpenVPN/openvpn/releases/tag/v2.6.21) and
[2.7.5](https://github.com/OpenVPN/openvpn/releases/tag/v2.7.5)
(see the [release history](https://community.openvpn.net/ReleaseHistory#openvpn-2621-released-1-july-2026);
the GitHub tags were published on 2 July). Between them they fix **six CVEs**:

| CVE | Issue |
|---|---|
| [CVE-2026-12996](https://security-tracker.debian.org/tracker/CVE-2026-12996) | Use-after-free in `ack_write_buf()`, reachable from control-channel and authentication packets |
| [CVE-2026-13117](https://security-tracker.debian.org/tracker/CVE-2026-13117) | Use-after-free in `tls_wrap_reneg()`, reachable from dynamic `tls-crypt` control-channel packets |
| [CVE-2026-13122](https://security-tracker.debian.org/tracker/CVE-2026-13122) | Crash on a malformed `auth-token` when `external-auth` is enabled |
| [CVE-2026-12932](https://security-tracker.debian.org/tracker/CVE-2026-12932) | Memory leak in `tls-crypt-v2` client key handling, leading to OOM |
| [CVE-2026-11771](https://security-tracker.debian.org/tracker/CVE-2026-11771) | 1-byte buffer overrun on NTLMv2 proxy responses |
| [CVE-2026-13698](https://security-tracker.debian.org/tracker/CVE-2026-13698) | Memory leak on reception of `tls-crypt-v2` packets, causing OOM and crashes |

To be fair to Alpine: several of these are primarily *server*-side denial of
service, so a client-only image like this one is less exposed than an OpenVPN
server would be. The point of the case study is not the severity — it is **how
long each distribution took to ship a fix at all**.

### The timeline

| Date (July 2026) | Debian | Alpine |
|---|---|---|
| **1st** | [OpenVPN 2.6.21](https://github.com/OpenVPN/openvpn/releases/tag/v2.6.21) released, fixing six CVEs | [OpenVPN 2.7.5](https://github.com/OpenVPN/openvpn/releases/tag/v2.7.5) released, fixing the same six CVEs |
| **3rd** | [DSA-6376-1](https://lists.debian.org/debian-security-announce/2026/msg00287.html) — `openvpn 2.6.14-1+deb13u3`, all six CVEs backported into *trixie*. **2 days after release.** | [aports issue #18308](https://gitlab.alpinelinux.org/alpine/aports/-/work_items/18308) opened, asking someone to upgrade the package to 2.7.5 |
| **4th** | nightly rebuild → patched image available on `docker pull` | |
| **5th–12th** | | |
| **13th** | | aports commit [`f84ec99`](https://github.com/alpinelinux/aports/commit/f84ec990) — `pkgver` bumped to 2.7.5 on `3.24-stable`. **12 days after release.** |
| **14th** | | nightly rebuild → patched image available on `docker pull` |
| **Total, upstream → your machine** | **~3 days** | **~13 days** |

The empty cells are the point. After 4 July Debian had nothing left to do, while
Alpine users waited another nine days. For those ten days the Alpine variant of
this image shipped a known-vulnerable OpenVPN and the Debian variant did not.
Our pipeline behaved identically in both cases — it rebuilt the night the
package changed — so the whole difference happened upstream of us.

### Why the two distributions behave so differently

- **Debian backports fixes into the frozen version.** A Debian stable release
  pins an upstream version for its whole life and the security team applies
  individual patches on top of it. That is why *trixie* still calls its package
  `2.6.14` while carrying fixes released in July 2026. A dedicated security
  team, a published advisory feed (DSA), and a `-security` suite that every
  Debian install already has enabled make the process **systematic**: the
  advisory and the fixed package land together, for every supported release.
- **Alpine ships version bumps.** An Alpine fix is usually a `pkgver` bump in
  `aports`, done by whoever maintains the package, and it moves at the speed of
  that one person. There is no dedicated security team and no per-package
  advisory stream comparable to DSA to hold the process to a schedule.

### Two lessons worth taking away

1. **A nightly rebuild only helps if the distribution has published a fix.**
   Our pipeline did its job in both cases — it rebuilt the night the package
   changed, and the image was pullable the next morning. Rebuilding nightly
   shortens *your* half of the delay; it cannot shorten the distribution’s.
   “Latest image” is not the same as “patched”.
2. **A higher version number is not a proxy for patch level.** Between 3 and 13
   July, Alpine 3.24 carried `openvpn 2.7.3` and Debian *trixie* carried
   `2.6.14-1+deb13u3`. The lower-looking number was the patched one. On Debian,
   the `+deb13uN` suffix is the part that tells you about security backports —
   check it, not the upstream version:

   ```bash
   docker run --rm ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest \
     bash -lc 'dpkg -s openvpn | grep ^Version'
   ```

   Current state of both sources is public:
   [Debian security tracker](https://security-tracker.debian.org/tracker/source-package/openvpn)
   ·
   [Alpine package](https://pkgs.alpinelinux.org/package/v3.24/main/x86_64/openvpn)

None of this makes Alpine a bad base image — it is smaller, and its current
stable branch tracks the 2.7 series that upstream now develops on. But if
predictable, documented security maintenance is what you are optimizing for,
**use the Debian variant**.

---

## Pulling from GitHub Container Registry (GHCR)

Both images are built for **`amd64`** and **`arm64`**.

Alpine:
```bash
docker pull ghcr.io/gfk/dperson-openvpn-client-longpass-alpine:latest
```

Debian:
```bash
docker pull ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest
```

Use in `docker-compose.yml` (example with Debian):
```yaml
services:
  openvpn:
    image: ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest
    cap_add: [NET_ADMIN]
    devices: ["/dev/net/tun"]
    environment:
      - TZ=America/Toronto
    volumes:
      - ./us-west-1-client.conf:/vpn/vpn.conf:ro
      - ./credentials-us-west.txt:/vpn/credentials-us-west.txt:ro
    restart: unless-stopped
```

Switch `...-debian:latest` to `...-alpine:latest` if you want the Alpine variant.

---

## Password length

Nothing is patched: both images run their distribution’s OpenVPN package unchanged. Here’s what limits the length of a password.

- **The client’s credential buffer: 4096 bytes when OpenVPN is built with PKCS#11 support, 128 otherwise.** That’s `USER_PASS_LEN` in OpenVPN’s `misc.h`. A build with PKCS#11 shows `[PKCS11]` in `openvpn --version`. Alpine’s package has it since Alpine 3.24, and so does Debian’s. Our build fails if either one ever drops it.
- **The control channel: about 1,600 characters, the real limit.** The client sends the username and password in a single control-channel message, along with key material, options and information about itself. That message must fit in 2048 bytes (`TLS_CHANNEL_BUF_SIZE` in `common.h`). With a default client config, the username and password together can be about 1,640 characters: in December 2026 we measured a 1,633-character password with a 13-character username, on both images. Options that send more information about the client, such as `push-peer-info` or `setenv UV_...`, lower that a little. Past the limit, the client logs `TLS Error: Key Method #2 write failed` and retries forever.
- **Your provider’s server must accept it too.** For example, an OpenVPN server that hands credentials to its script with `auth-user-pass-verify ... via-file` rejects passwords of 512 characters or more.
- **Going further takes protocol changes on both ends**, which no client image can make on its own. That’s why AWS Client VPN needs its own client for SAML.

Every image is tested before it’s published. In CI, a client and a server, both running the new image, connect with a 1,500-character password, and the server checks that it arrived intact (see [`.github/actions/openvpn-longpass-test`](.github/actions/openvpn-longpass-test)).

### Why `dperson/openvpn-client` stops at 127 characters

`dperson/openvpn-client` runs OpenVPN 2.4.9 from Alpine 3.12, built without PKCS#11, so its buffer is 128 bytes: 127 characters plus the terminating null byte. The same goes for [`utkuozdemir/dperson-openvpn-client`](https://github.com/utkuozdemir/dperson-openvpn-client) images built on Alpine 3.23 or earlier. Earlier versions of this image patched `USER_PASS_LEN` for that reason, and marked OpenVPN’s version with a `-longpass1` suffix. Now that the stock packages accept long passwords, both are gone.

---

## Local build (if you need it on a platform other than amd64 or arm64)

```yaml
services:
  openvpn:
    build:
      dockerfile: Dockerfile.alpine
    image: local/dperson-openvpn-client-longpass:latest
    cap_add: [NET_ADMIN]
    devices: ["/dev/net/tun"]
    environment:
      - TZ=America/Toronto
    volumes:
      - ./us-west-1-client.conf:/vpn/vpn.conf:ro
      - ./credentials-us-west.txt:/vpn/credentials-us-west.txt:ro
    restart: unless-stopped
```

For Alpine, specify `Dockerfile.alpine`. For Debian, use `Dockerfile.debian`.

---

## Verifying an image

Check that OpenVPN is built with PKCS#11 support: the first line must contain `[PKCS11]`.
```bash
docker run --rm ghcr.io/gfk/dperson-openvpn-client-longpass-alpine:latest /usr/sbin/openvpn --version
docker run --rm ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest /usr/sbin/openvpn --version
```

Check the package version, including Debian’s security-update suffix (`+debNNuN`):
```bash
docker run --rm --entrypoint apk ghcr.io/gfk/dperson-openvpn-client-longpass-alpine:latest   list -I openvpn
docker run --rm ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest   bash -lc 'dpkg -s openvpn | grep ^Version'
```

Run the long-password test against any image (needs Linux, Docker and `openssl`):
```bash
bash .github/actions/openvpn-longpass-test/test.sh ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest 1500
```

---

## Using the dperson flags (unchanged)

See the [`dperson/openvpn-client`](https://github.com/dperson/openvpn-client) README for the full instructions.

```bash
docker run --rm --cap-add=NET_ADMIN --device /dev/net/tun   -v $PWD/ovpn:/vpn   ghcr.io/gfk/dperson-openvpn-client-longpass-debian:latest   -v 'vpn.server.example;USERNAME;A_very_long_password'   -r 192.168.1.0/24 -f ""
```

---

## Security notes

- Requires `NET_ADMIN` + `/dev/net/tun`.
- Runs via `sg vpn` group drop.
- Mount only what you need into `/vpn` (use `:ro`).

---

## Credits

- [`dperson/openvpn-client`](https://github.com/dperson/openvpn-client) for base UX
- [`utkuozdemir/dperson-openvpn-client`](https://github.com/utkuozdemir/dperson-openvpn-client) for the inspiration about the automated build with the latest versions 
- OpenVPN & Debian/Alpine maintainers
- Motivation: connecting to **1NCE VPN** service with JWT credentials >128 chars

---

## License

[AGPL-3.0](https://www.gnu.org/licenses/agpl-3.0.en.html)
