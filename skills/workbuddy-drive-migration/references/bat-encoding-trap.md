# The bat Encoding Trap: Non-ASCII + Brackets

## Symptom

A batch file with non-ASCII text and parentheses produces errors like:

  'xxx is not recognized as an internal or external command'
  "was unexpected at this time"

Typical triggers:

  echo   (user-level env var, permanent)       <- leading bracket after echo
  set /p "X=Start now? (Y/N, default N): "     <- bracket inside a prompt
  if "%X%"=="Y" ( ... ) else ( ... )           <- if/else block
  echo  failed ^(code %RC%^), aborted          <- escaped brackets

## Root cause

cmd.exe parses bat files byte by byte using the active code page. A UTF-8 encoded Chinese
character is 3 bytes; some of those bytes equal 0x28 '(' or 0x29 ')'. cmd.exe reads them as
paren tokens. With "chcp 65001" the display may look fine, but parsing still corrupts syntax -
echo becomes ec(h)o, or else gets split, producing "xxx is not recognized".

"chcp 65001" does not fix this; it only changes console rendering.

## Additional trap: LF vs CRLF

Files written by Unix-style tooling have LF-only endings. cmd.exe expects CRLF; goto labels and
if/else blocks may misparse, causing "runs but jumps wrong / hangs". Verify:

```python
data = open(path,'rb').read()
crlf = data.count(b'\r\n')
lone_lf = data.count(b'\n') - crlf   # must be 0
```

Fix: data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n').

## The robust fix

1. Keep bat files PURE ASCII. Put all user-facing text in English.
2. Write with CRLF line endings.
3. Do not rely on chcp to make non-ASCII safe.
4. Verify with a byte scan: no byte > 127, lone LF count = 0.

Pure ASCII + CRLF parses identically under every code page. "Keep Chinese but remove brackets"
is only a partial fix - other non-ASCII bytes can still collide with syntax characters.
