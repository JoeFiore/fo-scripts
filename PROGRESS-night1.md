# 28.30 port progress - night probes, Dec 21 ~8:00-8:30 PM ET
Binary probed: D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe
.text section: file offset 1536, size 210,847,744 bytes, rva base 0x1000.
Probe scripts: github.com/JoeFiore/fo-scripts (ancfind.ps1..ancfind6.ps1), cloned on the PC at
C:\Users\joe\Documents\GitHub\fo-scripts. Outputs in D:\FoTools\fes_build\ancfind*.out.

## VERIFIED EngineOffsets for 28.30 (rva = file image base-relative, verified statically this session)
- ObjectArray (GUObjectArray): 0x1176AB00  (ObjectArrayReference pattern + alternate, 12 hits all same target)
- StaticFindObject: 0x12933D0  (Erbium UE>=5.3 pattern #1, unique hit; prologue 48 89 74 24 08 48 89 7C 24 18 55 41 54 41 55 41 56 41 57 48 8B EC 48 83 EC 60 4C 8B ..)
- StaticLoadObject: 0x19EDA64  (Erbium UE>=5.4 pattern #1, unique hit; prologue 40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 28 F7 FF FF 48 81 EC D8 09 00 00;
  corroborated: the "Failed to find object '{ClassName} {OuterName}.{ObjectName}'" literal at rva 0xDF883F0 is LEA-referenced at 0x19EDEA3, inside this function)
- SpawnActor: 0x1999190  (STAT_SpawnActorTime route, same as Erbium's >=4.27 path: literal rva 0xE8D7568, LEA ref 0x1999210, backward 0x80B to 48 8B C4 prologue
  "48 8B C4 55 53 56 57 41 54 41 55 41 56 41 57 48 8D A8 68 F3 FF FF 48 81 ..")
- NameConstructor: 0x10660AC  (ClientIgnoreLookInput literal rva 0xE8FB780, LEA ref 0xA38C66; call target verified by dump: after CC CC padding the function
  starts 48 89 5C 24 10 55 56 57 48 81 EC 40 04 00 00 and immediately movzx-reads a wchar string arg = FName ctor (FName*, const TCHAR*))
- MemoryRealloc: 0x43DC21C  (FES/ Erbium shared pattern, unique hit)
- ProcessEvent: AUTO (AccessNoneNoContext literal present at rva 0xDFC8BD8; FES forward-scans 40 55 after the string ref at runtime, plus vtable-probe fallback.
  My static LEA scan found 0 refs, so runtime resolution must be tested at boot.)
- NameToString: OPEN (FES pattern "48 89 5C 24 ? 57 48 83 EC 40 83 79 04 00 48 8B DA 48 8B F9" has 0 hits in 28.30).
  Need either a new pattern, a manual RVA, or confirm FES's IsComplete tolerates 0 (28.20-style FNamePool decode fallback exists in Erbium Core.h if needed).

## Anchor literal status in 28.30 (vs season-13 defaults)
- "STAT_LoadObject" ABSENT (their StaticLoadObject anchor) - use the manual RVA above instead.
- "Illegal call to StaticFindObject() while serializing object data!" ABSENT; 28.30 has the StaticFindObjectFast() variant at rva 0xFE51B10/0xFE51C06 (0 LEA refs).
- "AccessNoneNoContext" present (ProcessEvent anchor OK).
- "ClientIgnoreLookInput" present (NameConstructor anchor OK).
- "SpawnActor failed because no class was specified" present at rva 0xFF29480 but 0 LEA refs (referenced differently); use STAT_SpawnActorTime route.

## Known-good structural facts (from Erbium 28.20 work, carried to 28.30 pending boot test)
- FName ctor convention (FName*, wchar*, 1); Offset_Internal 0x3C, FieldMask 0x6B, FField_Next 0x18; chunked GObjects.

## Next steps (build session)
1. Write the EngineOffsets block into Season28BuildProfile.cpp with the verified RVAs above (ObjectArray, StaticFindObject, StaticLoadObject, SpawnActor,
   NameConstructor, MemoryRealloc explicit; ProcessEvent + NameToString left to scan/fallback).
2. Create season-28 branch off main, drop profile in, build with VS2026 MSBuild (v145) like the season-13 build.
3. First boot with bots OFF (Configuration: bPlayerBots=false) while Joseph is off the PC; watch for ProcessEvent + NameToString resolution failures in the log.
4. Fix those two, then enable bots (Phoebe) and test in a live match.
5. Ch5 netcode (Iris) remains the known big risk after the hooks come up.
