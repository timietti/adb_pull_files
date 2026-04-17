# adb_pull_files

Pulls files from an Android device over ADB given a list of file paths, saving each file locally with the full path encoded in the filename.

## Usage

```bash
bash adb_pull_files.sh <input_file> <output_dir>
```

- `input_file` — text file with one device file path per line
- `output_dir` — local directory to save pulled files into (created if it doesn't exist)

## Example
List of files can be created, for example, by running:
```bash
adb shell find / -type f 2>/dev/null > paths.txt
```

`paths.txt`:
```
/data/data/com.example.app/databases/app.db
/sdcard/DCIM/photo.jpg
# this line is a comment and will be skipped
```

```bash
bash adb_pull_files.sh paths.txt ./output
```

Output files in `./output/`:
```
data__data__com.example.app__databases__app.db
sdcard__DCIM__photo.jpg
```

The leading `/` is stripped and all remaining `/` separators are replaced with `__`.

## Timeout behaviour

| Situation | Action |
|---|---|
| Completes in under 5s, data written | Keep file |
| Completes in under 5s, no data | Skip (not found or unreadable) |
| Still running at 5s, no data | Kill and skip |
| Still running at 5s, data present | Wait another 5s |
| Still running at 10s, no new data since 5s | Kill and skip |
| Still running at 10s, data still growing | Wait for full completion |

## Logging

All output is written to `adb_pull_files.log` in the current directory (appended across runs) as well as printed to the terminal. Each log line is prefixed with a UTC timestamp:

```
[2026-04-17 14:23:01] Pulling: /data/data/com.example.app/databases/app.db -> ./output/data__data__...
[2026-04-17 14:23:06] Skipping: /sdcard/missing.txt (no output after 5s)
```

## Requirements

- `adb` installed and on `PATH`
- Android device connected with USB debugging enabled
- Bash with standard utilities (`wc`, `seq`, `tee`)
