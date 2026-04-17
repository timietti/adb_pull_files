#!/bin/bash


if [ "$#" -lt 2 ]; then
    echo "Usage: $0 <input_file> <output_dir>"
    exit 1
fi

INPUT_FILE="$1"
OUT_DIR="$2"

if [ ! -f "$INPUT_FILE" ]; then
    echo "Error: input file '$INPUT_FILE' not found"
    exit 1
fi

mkdir -p "$OUT_DIR"

exec > >(tee >(while IFS= read -r line; do printf '[%s] %s\n' "$(date -u '+%Y-%m-%d %H:%M:%S')" "$line"; done >> adb_pull_files.log)) 2>&1

# Start adb server and get list of connected devices
echo "Starting ADB server..."
adb start-server

mapfile -t devices < <(adb devices | tail -n +2 | awk 'NF && $2=="device" {print $1}')

if [ ${#devices[@]} -eq 0 ]; then
    echo "Error: no devices connected"
    exit 1
elif [ ${#devices[@]} -eq 1 ]; then
    ADB_SERIAL="${devices[0]}"
    echo "Using device: $ADB_SERIAL"
else
    echo "Multiple devices found:"
    for i in "${!devices[@]}"; do
        echo "  [$((i+1))] ${devices[$i]}"
    done
    while true; do
        read -rp "Select device [1-${#devices[@]}]: " choice </dev/tty
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#devices[@]}" ]; then
            ADB_SERIAL="${devices[$((choice-1))]}"
            echo "Using device: $ADB_SERIAL"
            break
        fi
        echo "Invalid selection, try again"
    done
fi

while IFS= read -r filepath || [ -n "$filepath" ]; do
    # Skip empty lines and comments
    [[ -z "$filepath" || "$filepath" == \#* ]] && continue

    # Convert /dir1/dir2/file.ext -> dir1__dir2__file.ext
    outname="${filepath#/}"          # strip leading slash
    outname="${outname//\//__}"      # replace all / with __

    outpath="$OUT_DIR/$outname"

    echo "Pulling: $filepath -> $outpath"
    adb -s "$ADB_SERIAL" shell cat "$filepath" < /dev/null > "$outpath" 2>/dev/null &
    adb_pid=$!

    # Wait up to 5s in 0.1s increments, return early if process finishes
    for i in $(seq 1 50); do
        kill -0 $adb_pid 2>/dev/null || break
        sleep 0.1
    done

    if kill -0 $adb_pid 2>/dev/null; then
        # Still running after 5s — check if any data was written
        if [ ! -s "$outpath" ]; then
            kill $adb_pid 2>/dev/null
            wait $adb_pid 2>/dev/null
            echo "  Skipping: $filepath (no output after 5s)"
            rm -f "$outpath"
            continue
        fi

        # Data exists at 5s — record size and wait another 5s
        size_at_5s=$(wc -c < "$outpath")

        for i in $(seq 1 50); do
            kill -0 $adb_pid 2>/dev/null || break
            sleep 0.1
        done

        if kill -0 $adb_pid 2>/dev/null; then
            # Still running after 10s — check if more data came in since 5s
            size_at_10s=$(wc -c < "$outpath")
            if [ "$size_at_10s" -le "$size_at_5s" ]; then
                kill $adb_pid 2>/dev/null
                wait $adb_pid 2>/dev/null
                echo "  Skipping: $filepath (no new data between 5s and 10s)"
                rm -f "$outpath"
                continue
            fi
        fi

        # Still growing or finished between 5s-10s — wait for full completion
        wait $adb_pid
    else
        # Finished within 5s — check if any data was written
        wait $adb_pid
        if [ ! -s "$outpath" ]; then
            echo "  Skipping: $filepath (not found or unreadable)"
            rm -f "$outpath"
            continue
        fi
    fi

done < "$INPUT_FILE"

echo "Done."
