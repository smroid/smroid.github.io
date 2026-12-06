# Functions for unpack.sh and the board-specific unpack scripts, which source
# this file from the destination Cedar component directory.

# Replaces system file $1 with standard input, owned by root with mode $2
# (default 644), if it differs. The new version is written alongside and
# renamed into place, so the file is never missing or partly written, then the
# directory is synced, so the change is on storage when this returns. Sets
# REPLACED to 1 if it was replaced, else 0. Returns nonzero on failure, leaving
# the file as it was.
replace_system_file() {
    local dest=$1 mode=${2:-644} temp
    REPLACED=0
    temp=$(sudo mktemp "$(dirname "$dest")/.$(basename "$dest").XXXXXX") || return 1
    if ! sudo tee "$temp" > /dev/null || ! sudo chmod $mode "$temp"; then
        sudo rm -f "$temp"
        return 1
    fi
    if sudo cmp -s "$temp" "$dest" && [ "$(sudo stat -c %a "$dest")" = $mode ]; then
        sudo rm -f "$temp"
        echo "  already up to date, skipping"
        return 0
    fi
    if ! sudo sync "$temp" || ! sudo mv "$temp" "$dest"; then
        sudo rm -f "$temp"
        return 1
    fi
    sudo sync "$(dirname "$dest")" || return 1
    REPLACED=1
    echo "  installed $dest"
}
