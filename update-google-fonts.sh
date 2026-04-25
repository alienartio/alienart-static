#!/bin/bash
#
# Update Google Fonts to latest versions from https://github.com/google/fonts
#
# Iterates every font family in google/fonts (apache, ofl, ufl) and copies
# its .ttf files into static/fonts/<lowercase-family>/. Existing folders are
# overwritten by filename only (never bulk-deleted), and new folders are
# created for families that don't yet exist locally. Variant suffixes inside
# square brackets (e.g. "Roboto[wdth,wght].ttf") are stripped.
#
# Usage: ./update-google-fonts.sh [path-to-google-fonts-clone]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="$SCRIPT_DIR/static/fonts"
REPO_DIR="${1:-/tmp/google-fonts-repo}"
REPO_URL="https://github.com/google/fonts.git"

if [ ! -d "$DEST_DIR" ]; then
    echo "Destination not found: $DEST_DIR" >&2
    exit 1
fi

# 1. Get / refresh shallow clone of google/fonts
if [ -d "$REPO_DIR/.git" ]; then
    echo "Updating existing clone at $REPO_DIR"
    git -C "$REPO_DIR" fetch --depth=1 origin main
    git -C "$REPO_DIR" reset --hard origin/main
else
    echo "Cloning google/fonts (shallow) to $REPO_DIR"
    git clone --depth=1 --filter=blob:none --no-tags "$REPO_URL" "$REPO_DIR"
fi

# 2. Iterate over every upstream family and copy its .ttf files into
#    static/fonts/<lowercase-name>/.
updated=0
added=0
empty=0
added_list=()

for top in apache ofl ufl; do
    [ -d "$REPO_DIR/$top" ] || continue
    for src_path in "$REPO_DIR/$top"/*/; do
        [ -d "$src_path" ] || continue
        family=$(basename "$src_path")
        family_lc=$(echo "$family" | tr '[:upper:]' '[:lower:]')
        font_dir="$DEST_DIR/$family_lc/"

        # Collect .ttf files from the family root and from the static/
        # subdirectory upstream uses for static instances of variable fonts.
        new_files_list=$(
            find "$src_path" -maxdepth 1 -type f -name "*.ttf"
            if [ -d "${src_path}static" ]; then
                find "${src_path}static" -maxdepth 1 -type f -name "*.ttf"
            fi
        )
        if [ -z "$new_files_list" ]; then
            empty=$((empty + 1))
            continue
        fi

        if [ -d "$font_dir" ]; then
            updated=$((updated + 1))
        else
            mkdir -p "$font_dir"
            added=$((added + 1))
            added_list+=("$family_lc")
        fi

        # Overwrite by name only — never bulk-delete. Some families ship a
        # variable font upstream while this repo still keeps the per-weight
        # static instances; deleting them would lose data.
        while IFS= read -r src_file; do
            [ -n "$src_file" ] || continue
            filename=$(basename "$src_file")
            new_filename=$(echo "$filename" | sed 's/\[[^]]*\]//g')
            cp "$src_file" "$font_dir$new_filename"
        done <<< "$new_files_list"
    done
done

echo
echo "Done."
echo "  Updated existing families: $updated"
echo "  Added new families: $added"
echo "  Upstream families with no .ttf (skipped): $empty"
if [ "$added" -gt 0 ]; then
    echo
    echo "New families added:"
    printf '  - %s\n' "${added_list[@]}"
fi
