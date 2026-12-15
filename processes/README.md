# Jellyfin on Samsung TV (`install_jellyfin_tv.sh`)

`install_jellyfin_tv.sh` installs Tizen Studio CLI + the Samsung TV extension, registers your Samsung certificate profile, builds the latest `jellyfin-web` release with `jellyfin-tizen`, verifies the signed `Jellyfin.wgt`, and installs it on a Samsung Tizen TV over `sdb`.

If `/tmp/jellyfin-tizen/Jellyfin.wgt` already exists and Tizen Studio CLI is installed, the script skips dependency installation and building and goes straight to verification and TV deployment. Remove `/tmp/jellyfin-tizen/Jellyfin.wgt` to force a fresh build.

## Prerequisites on the TV

Enabling Developer Mode is a one-time setup (unless your PC's local IP changes or a TV firmware update disables it):

1. Connect the TV and your PC to the same local network.
2. Find your PC's local IP (`hostname -I`).
3. On the TV, open **Apps** and press **`1` `2` `3` `4` `5`** on the remote (use the **`123`** button on Smart Remotes without a numpad).
4. Set **Developer Mode** to **ON**, enter your PC's IP in **Host PC IP**, and select **OK**.
5. **Full-reboot the TV** (hold the remote power button until the TV restarts / Samsung logo appears — regular standby is not enough).
6. Find the TV's IP under **Settings → Network → Network Status → IP Settings**.

## Usage

```bash
./processes/install_jellyfin_tv.sh
# or override the TV IP:
TV_IP=<TV_IP> ./processes/install_jellyfin_tv.sh
```

The script prompts for the Samsung `author.p12` and `distributor.p12` passwords when registering the security profile for the first time (or you can pass `CERT_AUTHOR_PASSWORD` and `CERT_DIST_PASSWORD` via environment variables).

### Checking certificate passwords and expiration

```bash
# Verify .p12 passwords (add -legacy if OpenSSL 3 reports unsupported ciphers)
openssl pkcs12 -info -noout -in ~/Documents/Certificates/SamsungCertificate/<PROFILE>/author.p12
openssl pkcs12 -info -noout -in ~/Documents/Certificates/SamsungCertificate/<PROFILE>/distributor.p12

# Check certificate validity dates
openssl x509 -noout -subject -dates -in ~/Documents/Certificates/SamsungCertificate/<PROFILE>/author.crt
openssl x509 -noout -subject -dates -in ~/Documents/Certificates/SamsungCertificate/<PROFILE>/distributor.crt
```

## Troubleshooting

### `failed to connect to <TV_IP>:26101`

- **Host PC IP mismatch:** Run `hostname -I` and verify it matches **Host PC IP** in TV **Apps → `12345`**. Full-reboot the TV after changing it.
- **Developer Mode inactive:** Confirm the red **Developer Mode** banner appears at the top of the TV **Apps** screen.
- **TV unreachable or asleep:** Make sure the TV is powered on and responds to `ping -c 1 <TV_IP>`.
- **Stale SDB daemon:** Reset it with `~/Applications/tizen-studio/tools/sdb kill-server` and retry.

### `install failed[118, -12], reason: Check certificate error : :Certificate in signature was expired.:<-6>`

Samsung developer certificates (`author.crt` and `distributor.crt`) are only valid for **1 year**. Once expired, the TV rejects packages signed with them.

To renew the certificates and re-deploy:

1. **Connect to the TV** so Certificate Manager can auto-detect the TV's DUID:

   ```bash
   ~/Applications/tizen-studio/tools/sdb connect <TV_IP>
   ```

2. **Install and launch Tizen Studio Certificate Manager** (required for Samsung Account browser OAuth):

   ```bash
   ~/Applications/tizen-studio/package-manager/package-manager-cli.bin install --accept-license Certificate-Manager
   ~/Applications/tizen-studio/tools/certificate-manager/certificate-manager
   ```

3. **Create a new Samsung TV profile:**
   - Remove the old expired profile if reusing the same profile name:

     ```bash
     ~/Applications/tizen-studio/tools/ide/bin/tizen security-profiles remove -n <PROFILE>
     ```

   - In Certificate Manager, click **+** → **Samsung** → **TV** → enter `<PROFILE>`.
   - Create a new author certificate, sign into your Samsung Account, and create a new distributor certificate (confirm your TV's DUID is listed).
   - Back up the new files from `~/SamsungCertificate/<PROFILE>/` to `~/Documents/Certificates/SamsungCertificate/<PROFILE>/`.
4. **Uninstall the existing Jellyfin app on the TV** (if installed) — Tizen rejects updating an app signed with a different author certificate.
5. **Re-sign and deploy** (no need to rebuild `jellyfin-web` if `/tmp/jellyfin-tizen/.buildResult` still exists):

   ```bash
   cd /tmp/jellyfin-tizen
   rm -f Jellyfin.wgt
   ~/Applications/tizen-studio/tools/ide/bin/tizen package -t wgt -s <PROFILE> -o . -- .buildResult
   ```

   Then re-run `./processes/install_jellyfin_tv.sh` to install the newly signed `Jellyfin.wgt`.
