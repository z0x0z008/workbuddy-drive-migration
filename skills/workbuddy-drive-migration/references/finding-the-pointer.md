# Finding the Config-Dir Pointer in app.asar

The decisive question in any migration: how does the app decide where its data lives?
Electron apps bundle main-process JS into app.asar. The pointer logic is recoverable.

## Step 1 - Confirm the env-var clue from the live process

Inspect the running process environment. Look for:

  WORKBUDDY_CONFIG_DIR=<some path>
  WORKBUDDY_DATA_FOLDER_NAME=.workbuddy

If WORKBUDDY_CONFIG_DIR is set, the app already uses a pointer. Determine whether it is
persistent (HKCU\Environment) or computed in-memory at startup. Check both registry hives:
HKCU\Environment and HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment.
If absent from registry but present in the process, the app computes it at launch.

## Step 2 - Parse app.asar (documented archive format)

asar layout: bytes [12:16] are a little-endian uint32 giving the header size; the JSON
directory tree starts at byte 16; content offsets in the JSON are relative to 16 + headerSize.

```python
import struct, re
p = r"D:/HRSoftstore/Install/WorkBuddy/versions/<ver>/resources/app.asar"
raw = open(p, 'rb').read()
hsize = struct.unpack('<I', raw[12:16])[0]
header = raw[16:16+hsize].decode('utf-8', 'replace')
base = 16 + hsize
m = re.search(r'"workbuddy-product-config\.js":\{"size":(\d+),"offset":"?(\d+)"?', header)
size, off = int(m.group(1)), int(m.group(2))
src = raw[base+off:base+off+size].decode('utf-8', 'replace')
```

## Step 3 - Trace the resolution chain

Chain found in 5.13.2:
configureElectronApp -> t.l() [workbuddy-paths.js] -> getWorkbuddyConfigDir()
-> t.v() [workbuddy-product-config.js] -> resolveWorkbuddyConfigDir()

```js
function resolveWorkbuddyConfigDir() {
  return readWorkbuddyConfigDirEnvValue()?.normalized
      || d.join(u.homedir(), resolveWorkbuddyDataFolderName());
}
```

readWorkbuddyConfigDirEnvValue iterates variable names (WORKBUDDY_CONFIG_DIR and aliases),
returns the first with a value. No existence validation - pure string priority.

## Step 4 - Confirm derived directories

In workbuddy-paths.js verify skills/logs/app/session are all joined from the config dir:
getWorkbuddyUserDataDir, getWorkbuddySkillsDir, getWorkbuddyLogsDir, getWorkbuddySessionDataDir.
If so, one pointer controls the whole tree.

## Conclusion

If env-var wins, migration is a pointer change, not a physical move. This dissolves the
"directory locked by running app" deadlock entirely.

## Watch-out: version drift

International builds may use ~/.workbuddy-ai with WORKBUDDY_AI_CONFIG_DIR. Always confirm the
actual folder name from the live process on the target machine.
