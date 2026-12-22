$ErrorActionPreference = 'Stop'
$repo = 'C:\Users\joe\Documents\GitHub\FortExternalServer'
function Fail($msg) { throw $msg }

# --- 1. FortBuildProfile.h ---
$fh = "$repo\Source\FortniteGame\Public\Versioning\FortBuildProfile.h"
$h = [System.IO.File]::ReadAllLines($fh)
if (($h | Where-Object { $_ -match 'FEngineFunctionProfile' }).Count -gt 0) { 'FortBuildProfile.h already patched' }
else {
  $i = $null
  for ($k = 0; $k -lt $h.Count; $k++) { if ($h[$k].Trim() -eq 'uint32 SpawnActor = 0;') { $i = $k } }
  if ($null -eq $i) { Fail 'anchor SpawnActor missing' }
  $j = $null
  for ($k = $i; $k -lt $h.Count; $k++) { if ($h[$k].Trim() -eq '};') { $j = $k; break } }
  if ($null -eq $j) { Fail 'struct close missing' }
  $block = @(
    '',
    '// Per-function RVAs for the networking/engine functions the pattern',
    '// scanner resolves. 0 means "let the scanner handle it".',
    'struct FEngineFunctionProfile',
    '{',
    '    uint32 NetDriverTickFlush = 0;',
    '    uint32 NetDriverInitListen = 0;',
    '    uint32 NetDriverNetDebug = 0;',
    '    uint32 WorldNotifyControlMessage = 0;',
    '    uint32 WorldNotifyAcceptingConnection = 0;',
    '    uint32 WorldWelcomePlayer = 0;',
    '    uint32 WorldSpawnPlayActor = 0;',
    '    uint32 ActorGetNetMode = 0;',
    '    uint32 OnlineSessionKickPlayer = 0;',
    '    uint32 BeaconPauseRequests = 0;',
    '    uint32 BeaconHostInitHost = 0;',
    '    uint32 BeaconNotifyAcceptingConnection = 0;',
    '    uint32 BeaconHostNotifyControlMessage = 0;',
    '    uint32 NetConnectionReceiveFString = 0;',
    '    uint32 NetConnectionReceiveUniqueIdRepl = 0;',
    '    uint32 CollectGarbage = 0;',
    '    uint32 PlayerControllerGetPlayerViewPoint = 0;',
    '    uint32 LocalPlayerSpawnPlayActor = 0;',
    '    uint32 AbilitySystemGiveAbility = 0;',
    '    uint32 AbilitySystemInternalTryActivateAbility = 0;',
    '    uint32 AbilitySystemMarkAbilitySpecDirty = 0;',
    '};'
  )
  $out = @()
  $out += $h[0..$j]
  $out += $block
  $out += $h[($j+1)..($h.Count-1)]
  $out2 = @()
  $memberDone = $false
  foreach ($line in $out) {
    $out2 += $line
    if (-not $memberDone -and $line.Trim() -eq 'FEngineOffsetProfile EngineOffsets;') { $out2 += '    FEngineFunctionProfile EngineFunctions;'; $memberDone = $true }
  }
  if (-not $memberDone) { Fail 'EngineOffsets member anchor missing' }
  [System.IO.File]::WriteAllLines($fh, $out2)
  'FortBuildProfile.h patched'
}

# --- 2. EngineRuntime.cpp ---
$er = "$repo\Source\Runtime\Engine\Private\Engine\EngineRuntime.cpp"
$e = [System.IO.File]::ReadAllLines($er)
if (($e | Where-Object { $_ -match 'SeedFromProfile' }).Count -gt 0) { 'EngineRuntime.cpp already patched' }
else {
  $inc = 'Runtime/Engine/Public/Engine/World.h'
  $k = $null
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) { if ($e[$i2] -match [regex]::Escape($inc)) { $k = $i2 } }
  if ($null -eq $k) { Fail 'world include missing' }
  $e2 = @()
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) {
    $e2 += $e[$i2]
    if ($i2 -eq $k) { $e2 += '#include "FortniteGame/Public/Versioning/FortBuildProfile.h"' }
  }
  $e = $e2

  $r2 = $null
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) { if ($e[$i2] -like '*ResolveAnchoredFallbacks(const class FSignatureScanner*') { $r2 = $i2; break } }
  if ($null -eq $r2) { Fail 'ResolveAnchoredFallbacks def missing' }
  $ret = $null
  for ($i2 = $r2; $i2 -ge 0; $i2--) { if ($e[$i2].Trim() -eq 'return true;') { $ret = $i2; break } }
  if ($null -eq $ret) { Fail 'return true missing' }
  $seed = @(
    '    // Profile fallback: a function the scanner failed to resolve falls back',
    "    // to the build profile's verified RVA. 0 means `"not provided`".",
    '    const FEngineFunctionProfile& Profile = GetActiveBuildProfile().EngineFunctions;',
    '',
    '    const auto SeedFromProfile = [this, &Profile](FRemoteAddress& Target, uint32 ProfileRva)',
    '    {',
    '        if (Target == InvalidRemoteAddress && ProfileRva != 0)',
    '        {',
    '            Target = static_cast<FRemoteAddress>(ProfileRva);',
    '        }',
    '    };',
    '',
    '    SeedFromProfile(Functions.NetDriverTickFlush, Profile.NetDriverTickFlush);',
    '    SeedFromProfile(Functions.NetDriverInitListen, Profile.NetDriverInitListen);',
    '    SeedFromProfile(Functions.NetDriverNetDebug, Profile.NetDriverNetDebug);',
    '    SeedFromProfile(Functions.WorldNotifyControlMessage, Profile.WorldNotifyControlMessage);',
    '    SeedFromProfile(Functions.WorldNotifyAcceptingConnection, Profile.WorldNotifyAcceptingConnection);',
    '    SeedFromProfile(Functions.WorldWelcomePlayer, Profile.WorldWelcomePlayer);',
    '    SeedFromProfile(Functions.WorldSpawnPlayActor, Profile.WorldSpawnPlayActor);',
    '    SeedFromProfile(Functions.ActorGetNetMode, Profile.ActorGetNetMode);',
    '    SeedFromProfile(Functions.OnlineSessionKickPlayer, Profile.OnlineSessionKickPlayer);',
    '    SeedFromProfile(Functions.BeaconPauseRequests, Profile.BeaconPauseRequests);',
    '    SeedFromProfile(Functions.BeaconHostInitHost, Profile.BeaconHostInitHost);',
    '    SeedFromProfile(Functions.BeaconNotifyAcceptingConnection, Profile.BeaconNotifyAcceptingConnection);',
    '    SeedFromProfile(Functions.BeaconHostNotifyControlMessage, Profile.BeaconHostNotifyControlMessage);',
    '    SeedFromProfile(Functions.NetConnectionReceiveFString, Profile.NetConnectionReceiveFString);',
    '    SeedFromProfile(Functions.NetConnectionReceiveUniqueIdRepl, Profile.NetConnectionReceiveUniqueIdRepl);',
    '    SeedFromProfile(Functions.CollectGarbage, Profile.CollectGarbage);',
    '    SeedFromProfile(Functions.PlayerControllerGetPlayerViewPoint, Profile.PlayerControllerGetPlayerViewPoint);',
    '    SeedFromProfile(Functions.LocalPlayerSpawnPlayActor, Profile.LocalPlayerSpawnPlayActor);',
    '    SeedFromProfile(Functions.AbilitySystemGiveAbility, Profile.AbilitySystemGiveAbility);',
    '    SeedFromProfile(Functions.AbilitySystemInternalTryActivateAbility, Profile.AbilitySystemInternalTryActivateAbility);',
    '    SeedFromProfile(Functions.AbilitySystemMarkAbilitySpecDirty, Profile.AbilitySystemMarkAbilitySpecDirty);',
    ''
  )
  $e2 = @()
  $e2 += $e[0..($ret-1)]
  $e2 += $seed
  $e2 += $e[$ret..($e.Count-1)]
  $e = $e2

  $gate = $null
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) { if ($e[$i2] -match 'not all resolved') { $gate = $i2 } }
  if ($null -eq $gate) { Fail 'gate log line missing' }
  $e[$gate] = '        UE_LOG_ERROR("Engine", "The networking functions required to host a match were not all resolved; continuing with partial resolution for this test build");'
  $rf = $null
  for ($i2 = $gate+1; $i2 -lt [Math]::Min($gate+5, $e.Count); $i2++) { if ($e[$i2].Trim() -eq 'return false;') { $rf = $i2; break } }
  if ($null -eq $rf) { Fail 'return false after gate missing' }
  $e2 = @()
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) { if ($i2 -ne $rf) { $e2 += $e[$i2] } }
  $e = $e2

  $ii = $null
  for ($i2 = 0; $i2 -lt $e.Count; $i2++) { if ($e[$i2] -match 'UnrealRuntime != nullptr && Functions.HasNetworkEssentials') { $ii = $i2 } }
  if ($null -ne $ii) { $e[$ii] = '    return UnrealRuntime != nullptr;' }
  [System.IO.File]::WriteAllLines($er, $e)
  'EngineRuntime.cpp patched'
}

# --- 3. Season28BuildProfile.cpp ---
$sp = "$repo\Source\FortniteGame\Private\Versioning\Season28BuildProfile.cpp"
$s = [System.IO.File]::ReadAllLines($sp)
if (($s | Where-Object { $_ -match 'EngineFunctions\.NetDriverTickFlush' }).Count -eq 0) {
  $k = $null
  for ($i2 = 0; $i2 -lt $s.Count; $i2++) { if ($s[$i2] -match 'EngineOffsets\.NameToString = 0;') { $k = $i2 } }
  if ($null -eq $k) { Fail 'NameToString anchor missing' }
  $block = @(
    '',
    '        // Networking function RVAs derived for 28.30 on Dec 21 (static',
    '        // derivation; see port-season28/PROGRESS-night1.md). Only confirmed',
    '        // identities are listed; everything else stays with the scanner.',
    '        Profile.EngineFunctions.NetDriverTickFlush = 0x19C6B78;',
    '        Profile.EngineFunctions.NetDriverInitListen = 0x6898CAC;',
    '        Profile.EngineFunctions.OnlineSessionKickPlayer = 0x24FD67C;',
    '        Profile.EngineFunctions.AbilitySystemGiveAbility = 0x72492BC;'
  )
  $s2 = @()
  $s2 += $s[0..$k]
  $s2 += $block
  $s2 += $s[($k+1)..($s.Count-1)]
  [System.IO.File]::WriteAllLines($sp, $s2)
  'Season28BuildProfile.cpp patched'
}
'all edits done'
