# Why the Junction Approach Fails (and the Deadlock)

## The tempting idea

Rename the original folder and create a directory junction at the old path:

  ren C:/Users/<user>/.workbuddy .workbuddy-old
  mklink /J C:/Users/<user>/.workbuddy D:\WorkBuddyData\.workbuddy

Windows apps follow junctions transparently, so the app thinks nothing changed.

## Why it deadlocks when the agent is inside the app

The agent runs inside the app's own processes. Those processes hold open handles into the data
directory (plugin executables even live inside it: ...\.workbuddy\plugins\cache\...). Therefore:

- App running -> directory locked -> rename fails with "access denied".
- App closed -> the agent stops -> no one remains to run the rename.

This is the "can't lift the chair you're sitting on" paradox. Retrying inside the session cannot
change it. The rename must be performed by an executor OUTSIDE the app - the user, double-clicking
a script from Explorer after fully quitting the app.

## Secondary failure: robocopy exit-code misjudgment

A related script bug: robocopy exit 11 means "copied successfully, some files skipped". A check
of "if RC >= 8 then abort" treats a healthy sync as failure and quits before the rename.
Correct rule: only >=16 is fatal. This made every run abort at step 1 and produced a misleading
"script ran but nothing changed" symptom.

## Why the env-var method is better

Changing WORKBUDDY_CONFIG_DIR never touches the locked directory:

1. Copy data to new location (safe while running - skip locked temp files).
2. Set the pointer (persistent via setx) so the NEXT launch reads the new path.
3. Leave the original directory untouched as a rollback copy.

No rename, no junction, no lock conflict, no self-termination paradox. The switch script still
must run externally when it kills processes, but the data-movement problem is fully solved.
