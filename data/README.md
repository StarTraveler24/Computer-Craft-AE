# Full original Warzone recipe export

The 291,887,917-byte original JSON is preserved losslessly as gzip, split into numbered binary files under raw/ for upload. None of the 41,553 records are removed, normalized, or deduplicated here. Restore locally using Python 3 (stdlib only):

```
python data/restore.py
```

Output: data/recipes-9cc27ae3-da56-45b9-a3ad-674bb32f62a8.json. The script verifies both gzip and original JSON SHA-256, checks the numbered parts, and uses atomic replacement only after validating. This file is for an offline importer, not a ComputerCraft filesystem. See exporter/README.md for schema notes and docs/PRIORITIES.md for importer requirements.

Original file SHA-256: 2c6d106f17ee4004531685c625436c92ddb42d0b511d53f4eed98adac0362fe9
Compressed SHA-256: 337db0fca6fedec8d391ff9eb792cfa46a9d03f63927e56d25eaf0c793f0a60f
