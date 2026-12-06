#!/bin/bash
set -e  # Exit on any error

if [ "$#" -ne 0 ]; then
    echo "Usage: $0" >&2
    exit 1
fi

# Current working directory is the destination Updater component.
echo "Creating directories..."
rm -rf bin data
mkdir -p bin
mkdir -p data

# Extract cedar-updater binary.
echo "Extracting cedar-updater binary..."
gunzip -k -c cedar-updater.gz > bin/cedar-updater
[ -s bin/cedar-updater ] || { echo "ERROR: bin/cedar-updater is empty after extraction" >&2; exit 1; }
file bin/cedar-updater | grep -q "ELF" || { echo "ERROR: bin/cedar-updater is not an ELF binary" >&2; exit 1; }
echo "Setting permissions on cedar-updater..."
chmod a+x bin/cedar-updater

# Extract/emplace data files.
echo "Copying data files..."
cp public_key.pem data/public_key.pem
openssl rsa -pubin -in data/public_key.pem -noout 2>/dev/null || { echo "ERROR: data/public_key.pem is not a valid RSA public key" >&2; exit 1; }

# Update updater.service with restart configuration (non-fatal if this fails).
# The new version is written alongside it and renamed into place, so the unit
# file is never missing or partly written, and is only replaced if it differs.
echo "Updating updater.service systemd configuration..."
if sudo bash << 'UPDATEEOF'
set -e  # This is a separate shell; stop before replacing the file on any error
SERVICE_FILE="/lib/systemd/system/updater.service"
TEMP_FILE=$(mktemp /lib/systemd/system/.updater.service.XXXXXX)
trap 'rm -f "$TEMP_FILE"' EXIT

awk '
    /^(Restart|RestartSec|StartLimitInterval|StartLimitBurst)=/ { next }
    /^ExecStart=/ {
        print
        print "Restart=on-failure"
        print "RestartSec=5"
        print "StartLimitInterval=60"
        print "StartLimitBurst=3"
        next
    }
    { print }
' "$SERVICE_FILE" > "$TEMP_FILE"
chmod 644 "$TEMP_FILE"

if cmp -s "$TEMP_FILE" "$SERVICE_FILE" && [ "$(stat -c %a "$SERVICE_FILE")" = 644 ]; then
    echo "updater.service already up to date, skipping"
    exit 0
fi
sync "$TEMP_FILE"
mv "$TEMP_FILE" "$SERVICE_FILE"
systemctl daemon-reload
echo "updater.service updated and systemd reloaded"
UPDATEEOF
then
    :
else
    echo "Warning: failed to update updater.service, continuing anyway"
fi

# Write everything unpacked and installed above to storage now, so that a power
# cut soon after the update can't leave the new files empty.
echo "Syncing storage..."
sync

echo "Unpack complete!"
