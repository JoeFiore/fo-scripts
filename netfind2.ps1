$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class N7 {
    public static long[] FindRvaTable(string path) {
        byte[] b = System.IO.File.ReadAllBytes(path);
        int pe = BitConverter.ToInt32(b, 0x3C);
        int nsec = BitConverter.ToInt16(b, pe + 6);
        int opt = BitConverter.ToInt16(b, pe + 20);
        int ss = pe + 24 + opt;
        var l = new List<long>();
        for (int s = 0; s < nsec; s++) {
            int o = ss + s * 40;
            l.Add(BitConverter.ToInt32(b, o + 12)); l.Add(BitConverter.ToInt32(b, o + 8));
            l.Add(BitConverter.ToInt32(b, o + 20)); l.Add(BitConverter.ToInt32(b, o + 16));
        }
        return l.ToArray();
    }
    public static long OffsetToRva(long[] t, long off) {
        for (int i = 0; i + 3 < t.Length; i += 4)
            if (off >= t[i+2] && off < t[i+2] + t[i+3]) return t[i] + (off - t[i+2]);
        return -1;
    }
    public static List<long> FindAllStr(byte[] data, string s, int max) {
        var res = new List<long>();
        byte[] pat = System.Text.Encoding.Unicode.GetBytes(s);
        for (long i = 0; i <= data.Length - pat.Length; i++) {
            bool ok = true;
            for (int j = 0; j < pat.Length; j++) { if (data[i+j] != pat[j]) { ok = false; break; } }
            if (ok) { res.Add(i); if (res.Count >= max) break; }
        }
        return res;
    }
    public static List<long> FindRefs(byte[] data, long[] tb, long strRva, int max) {
        var res = new List<long>();
        for (long i = 0; i + 7 <= tb[1]; i++) {
            int o = (int)(tb[0] + i);
            byte b0 = data[o];
            if ((b0 == 0x48 || b0 == 0x4C) && (data[o+1] == 0x8D || data[o+1] == 0x8B) && ((data[o+2] & 0xC7) == 0x05)) {
                int disp = BitConverter.ToInt32(data, o+3);
                long target = tb[2] + i + 7 + disp;
                if (target == strRva) { res.Add(tb[2] + i); if (res.Count >= max) return res; }
            }
        }
        return res;
    }
    public static List<long> FindPattern(byte[] data, long[] tb, string pat, int max) {
        var res = new List<long>();
        var toks = pat.Split(' ');
        int n = toks.Length;
        for (long i = 0; i + n <= tb[1]; i++) {
            bool ok = true;
            for (int j = 0; j < n; j++) {
                if (toks[j] == "?") continue;
                if (data[(int)tb[0] + (int)i + j] != Convert.ToByte(toks[j], 16)) { ok = false; break; }
            }
            if (ok) { res.Add(i); if (res.Count >= max) break; }
        }
        return res;
    }
    public static long PdataFunc(byte[] data, long pdOff, long pdSize, long rva) {
        long lo = 0, hi = pdSize / 12 - 1;
        while (lo <= hi) {
            long mid = (lo + hi) / 2;
            int o = (int)(pdOff + mid * 12);
            uint bb = BitConverter.ToUInt32(data, o);
            uint e = BitConverter.ToUInt32(data, o + 4);
            if (rva < bb) hi = mid - 1; else if (rva >= e) lo = mid + 1; else return bb;
        }
        return -1;
    }
    public static long BacktrackPrologue(byte[] data, long off, long span) {
        for (long i = 1; i <= span; i++) {
            long p = off - i;
            if (p < 0) return -1;
            if (data[p] == 0x40 && data[p+1] == 0x55) return p;
            if (data[p] == 0x48 && data[p+1] == 0x8B && data[p+2] == 0xC4) return p;
            if (data[p] == 0x48 && data[p+1] == 0x89 && data[p+2] == 0x5C) return p;
            if (data[p] == 0x4C && data[p+1] == 0x8B && data[p+2] == 0xDC) return p;
        }
        return -1;
    }
}
"@
$exe = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$b = [System.IO.File]::ReadAllBytes($exe)
$t = [N7]::FindRvaTable($exe)
$tb = $null; $pdOff = 0; $pdSize = 0
for ($i = 0; $i -lt $t.Length; $i += 4) {
  if ($t[$i] -eq 0x1000) { $tb = @($t[$i+2], $t[$i+3], $t[$i]) }
  if ($t[$i] -eq 0x11B81000) { $pdOff = $t[$i+2]; $pdSize = $t[$i+3] }
}
function Fx([long]$fn) { if ($fn -ge 0) { return '0x' + $fn.ToString('X') } else { return '-' } }
function RvaToOff([long]$rva) { for ($i=0; $i -lt $t.Length; $i+=4) { if ($rva -ge $t[$i] -and $rva -lt ($t[$i]+$t[$i+1]) -and ($rva-$t[$i]) -lt $t[$i+3]) { return $t[$i+2]+($rva-$t[$i]) } } return -1 }
'== InitListen ScanFor from 0x6898466 =='
$base = 0x6898466
$off = RvaToOff($base)
$found = 0
for ($j = 1; $j -lt 0x3000 -and $found -lt 3; $j++) {
  if ($b[$off+$j] -eq 0x4C -and $b[$off+$j+1] -eq 0x8B -and $b[$off+$j+2] -eq 0xDC) {
    $r2 = $base + $j
    $fn = [N7]::PdataFunc($b, $pdOff, $pdSize, $r2)
    "scanfor 4C 8B DC at 0x$($r2.ToString('X')) func $(Fx $fn)"
    $found++
  }
}
'== GetNetMode derivation from 0x63F7A9C =='
$gm = 0x63F7A9C
$off = RvaToOff($gm)
for ($j = 0; $j -lt 400; $j++) {
  if ($b[$off+$j] -eq 0xE8) {
    $p = $off+$j-1
    if ($b[$p] -ne 0x8B -and $b[$p] -ne 0xE7 -and $b[$p] -ne 0x24) {
      $rel = [BitConverter]::ToInt32($b, $off+$j+1)
      $tgt = $gm + $j + 5 + $rel
      "E8 at 0x$(($gm+$j).ToString('X')) -> target 0x$($tgt.ToString('X')) func $(Fx ([N7]::PdataFunc($b,$pdOff,$pdSize,$tgt)))"
      break
    }
  }
}
$patterns = @(
  @('FES WorldNotifyControlMessage','40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 45 33 F6 49 8B D9 44 89 74 24 ? 45 8B E6 48 8B 41 10 45 0F B6 F8 48 8B FA 4C 8B E9 4C 39 60 78'),
  @('FES WorldNotifyAcceptingConnection','40 55 48 83 EC 50 48 8B 41 10 48 8B E9 48 83 78 ? ? 74 45 80 3D ? ? ? ? ? 72 34 48 8B 05 ? ? ? ? 4C 8D 44 24 ? 48 89 44 24 ? 48 8D 0D ? ? ? ? 48 8D 05 ? ? ? ? 41 B9 ? ? ? ? BA ? ? ? ? 48 89 44 24 ?'),
  @('FES WorldWelcomePlayer','48 8B C4 55 48 8D A8 ? ? ? ? 48 81 EC ? ? ? ? 48 89 70 20'),
  @('FES WorldSpawnPlayActor','44 89 44 24 ? 48 89 54 24 ? 48 89 4C 24 ? 55 53 56 57 41 54 41 55 41 56 41 57 48 8D 6C 24 ? 48 81 EC ? ? ? ? 33 F6 48 8D 05 ? ? ? ? 89 75 67 4D 8B E9 4C 8B 65 77 49 39 04 24 74 2A 41 89 74 24 ? 41 39 74 24 ?'),
  @('FES ActorGetNetMode','48 89 5C 24 ? 57 48 83 EC 20 48 8B 01 48 8B D9 FF 90 ? ? ? ? 4C 8B 83 ? ? ? ? 48 8B F8 33 C0 48 C7 44 24'),
  @('FES OnlineSessionKickPlayer','48 89 5C 24 ? 48 89 74 24 ? 57 48 83 EC 20 49 8B F0 48 8B DA 48 85 D2 74 ? 48 8B BA ? ? ? ? 48'),
  @('FES BeaconPauseRequests','40 53 48 83 EC 30 48 8B D9 84 D2 74 68 80 3D ? ? ? ? ? 72 2C 48 8B 05 ? ? ? ? 4C 8D 44 24 ? 48 89 44 24 ?'),
  @('FES BeaconHostInitHost','48 8B C4 48 81 EC ? ? ? ? 48 89 58 18 4C 8D 05 ? ? ? ?'),
  @('FES BeaconNotifyAcceptingConnection','48 83 EC 48 48 8B 41 10 48 83 78 ? ?'),
  @('FES BeaconHostNotifyControlMessage','40 55 53 56 57 41 54 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 33 FF 48 89 4C 24 ? 89 7C 24 60 49 8B F1 48 8B 41 10 45 0F B6 E0 4C 8B F2 48 8B D9 44 8B FF 48 39 78 78 0F 85 ? ? ? ? 80 3D ? ? ? ? ?'),
  @('FES NetConnectionReceiveFString','40 55 53 56 57 41 56 48 8D 6C 24 ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 45 27 0F B6 41 28'),
  @('FES CollectGarbageCall','E8 ? ? ? ? EB 26 40 38 3D ? ? ? ?'),
  @('FES NetDriverNetDebug','40 55 56 41 56 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 8B 01 48 8B F1 FF 90 ? ? ? ? 4C 8B F0 48 85 C0 0F'),
  @('FES InternalTryActivateAbility','4C 89 4C 24 ? 4C 89 44 24 ? 89 54 24 10 55 53 56 57 41 54 41 57 48 8D AC 24')
)
foreach ($p in $patterns) {
  $hits = [N7]::FindPattern($b, $tb, $p[1], 8)
  $line = "PAT $($p[0]): $($hits.Count) hit(s)"
  foreach ($h in $hits) {
    $fn = [N7]::PdataFunc($b, $pdOff, $pdSize, $tb[2] + $h)
    $line += "  rva 0x$(($tb[2]+$h).ToString('X')) func $(Fx $fn)"
  }
  $line
}
'== prologue dumps =='
foreach ($r in @(0x19C6B78, 0x24FD67C, 0x72492BC, 0x242FAFC)) {
  $off = RvaToOff($r)
  $hex = ($b[$off..($off+23)] | ForEach-Object { $_.ToString('X2') }) -join ' '
  "0x$($r.ToString('X')): $hex"
}
function LitStart([long]$strRva) {
  $off = RvaToOff($strRva)
  for ($j = 1; $j -le 0x400; $j++) {
    if ($b[$off - 2*$j] -eq 0 -and $b[$off - 2*$j + 1] -eq 0) { return $strRva - 2*$j + 2 }
  }
  return $strRva
}
'== literal-start probe =='
foreach ($pair in @(
  @('WelcomePlayer','Join succeeded: %s'),
  @('WorldSpawnPlayActor','Join failure: %s'),
  @('InternalTryActivateAbility','InternalTryActivateAbility called with invalid Handle'),
  @('GiveAbility client','GiveAbilityAndActivateOnce called on ability'),
  @('BeaconHost InitHost failed','AOnlineBeaconHost::InitHost failed')
)) {
  $hits = [N7]::FindAllStr($b, $pair[1], 4)
  "== $($pair[0]) literal probe"
  foreach ($o in $hits) {
    $rva = [N7]::OffsetToRva($t, $o)
    if ($rva -lt 0) { continue }
    $lit = LitStart $rva
    $litOff = RvaToOff($lit)
    $s = ''
    for ($k = 0; $k -lt 160; $k += 2) {
      $c = $b[$litOff+$k] -bor ($b[$litOff+$k+1] -shl 8)
      if ($c -eq 0) { break }
      $s += [char]$c
    }
    "  hit 0x$($rva.ToString('X')) lit 0x$($lit.ToString('X')) [$s]"
    if ($lit -ne $rva) {
      $refs = [N7]::FindRefs($b, $tb, $lit, 4)
      foreach ($r in $refs) {
        $o2 = $tb[0] + ($r - $tb[2])
        $fn = [N7]::PdataFunc($b, $pdOff, $pdSize, $r)
        $bp = [N7]::BacktrackPrologue($b, $o2, 0x1400)
        $bpRva = if ($bp -ge 0) { [N7]::OffsetToRva($t, $bp) } else { -1 }
        "    lit ref rva 0x$($r.ToString('X')) func $(Fx $fn) backtrack $(Fx $bpRva)"
      }
      if ($refs.Count -eq 0) { "    (lit start has no refs either)" }
    }
  }
}
'done2'
