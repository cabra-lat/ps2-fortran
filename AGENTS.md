# Agent rules

- Tool calls must always use the standard function_calls / invoke / parameter format.
  Never emit SQML-style tool tags.
- The real PS2 is at 192.168.2.2.  `ps2client` defaults to 192.168.0.10
  (`$PS2HOSTNAME`), so always pass `-h 192.168.2.2` (or export
  `PS2HOSTNAME=192.168.2.2`).
- Hardware workflow: `ps2client -h 192.168.2.2 health` ->
  `resetcheck` -> `execee host:...`.  Always resetcheck before a run.
