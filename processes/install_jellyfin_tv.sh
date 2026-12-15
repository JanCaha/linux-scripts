TIZEN_STUDIO_LOC=$HOME/Applications/tizen-studio
TIZEN=$TIZEN_STUDIO_LOC/tools/ide/bin/tizen
SDB=$TIZEN_STUDIO_LOC/tools/sdb
TIZEN_PM=$TIZEN_STUDIO_LOC/package-manager/package-manager-cli.bin

TIZEN_STUDIO_VERSION=6.1
TIZEN_INSTALLER=web-cli_Tizen_Studio_${TIZEN_STUDIO_VERSION}_ubuntu-64.bin
TIZEN_INSTALLER_URL=https://download.tizen.org/sdk/Installer/tizen-studio_${TIZEN_STUDIO_VERSION}/$TIZEN_INSTALLER

# system dependencies for Tizen Studio CLI and the build
sudo apt-get update
sudo apt-get install -y git wget zip unzip pciutils gettext expect

# node/npm (skip if already available, e.g. via nvm)
if ! command -v npm >/dev/null 2>&1; then
    sudo apt-get install -y nodejs npm
fi

# download and install Tizen Studio CLI if the folder is missing or empty
if [ ! -d "$TIZEN_STUDIO_LOC" ] || [ -z "$(ls -A "$TIZEN_STUDIO_LOC")" ]; then
    mkdir -p "$(dirname "$TIZEN_STUDIO_LOC")"
    # installer refuses to install into an existing directory
    rmdir "$TIZEN_STUDIO_LOC" 2>/dev/null || true

    wget -O "/tmp/$TIZEN_INSTALLER" "$TIZEN_INSTALLER_URL"
    chmod +x "/tmp/$TIZEN_INSTALLER"
    "/tmp/$TIZEN_INSTALLER" --accept-license "$TIZEN_STUDIO_LOC"
    rm -f "/tmp/$TIZEN_INSTALLER"

    # Samsung TV extension (TV SDK, Samsung certificate extension)
    "$TIZEN_PM" install --accept-license cert-add-on TV-SAMSUNG-Public
fi

# create author certificate + security profile (needed to sign the .wgt) if missing
if ! "$TIZEN" security-profiles list | grep -q "Jellyfin"; then
    "$TIZEN" certificate -a Jellyfin -p 1234 -c CZ -n Jellyfin -f jellyfin-cert
    "$TIZEN" security-profiles add -n Jellyfin \
        -a "$HOME/tizen-studio-data/keystore/author/jellyfin-cert.p12" -p 1234
    "$TIZEN" security-profiles set-active -n Jellyfin
fi

cd /tmp
rm -rf jellyfin-web jellyfin-tizen
# latest release branch of jellyfin-web (release-X.Y.z / release-X.z)
JELLYFIN_WEB_BRANCH=$(git ls-remote --heads https://github.com/jellyfin/jellyfin-web.git 'release-*' \
    | awk -F/ '{print $NF}' | sort -V | tail -1)
echo "Using jellyfin-web branch: $JELLYFIN_WEB_BRANCH"
git clone --depth 1 -b "$JELLYFIN_WEB_BRANCH" https://github.com/jellyfin/jellyfin-web.git
git clone https://github.com/jellyfin/jellyfin-tizen.git

cd jellyfin-web
SKIP_PREPARE=1 npm ci --no-audit
USE_SYSTEM_FONTS=1 npm run build:production

cd ..

cd jellyfin-tizen
JELLYFIN_WEB_DIR=../jellyfin-web/dist npm ci --no-audit

$TIZEN build-web -e ".*" -e gulpfile.babel.js -e README.md -e "node_modules/*" -e "package*.json" -e "yarn.lock"
$TIZEN package -t wgt -s Jellyfin -o . -- .buildResult

# add IP of TV
$SDB connect 

$SDB devices

# get id from list above
TV_ID=
$TIZEN install-permit -t $TV_ID
$TIZEN install -n Jellyfin.wgt -t $TV_ID
