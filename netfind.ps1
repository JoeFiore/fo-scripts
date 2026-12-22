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
function RvaToOff([long]$rva) { for ($i=0; $i -lt $t.Length; $i+=4) { if ($rva -ge $t[$i] -and $rva -lt ($t[$i]+$t[$i+1]) -and ($rva-$t[$i]) -lt $t[$i+3]) { return $t[$i+2]+($rva-$t[$i]) } } return -1 }
function Fx([long]$fn) { if ($fn -ge 0) { return '0x' + $fn.ToString('X') } else { return '-' } }
function Probe([string]$name, [string]$s, [int]$maxrefs) {
  $hits = [N7]::FindAllStr($b, $s, 8)
  "== $name : $($hits.Count) string hit(s)"
  foreach ($o in $hits) {
    $rva = [N7]::OffsetToRva($t, $o)
    if ($rva -lt 0) { continue }
    "  str rva 0x$($rva.ToString('X'))"
    $refs = [N7]::FindRefs($b, $tb, $rva, $maxrefs)
    if ($refs.Count -eq 0) { "    (no lea/mov refs)" }
    foreach ($r in $refs) {
      $o2 = $tb[0] + ($r - $tb[2])
      $fn = [N7]::PdataFunc($b, $pdOff, $pdSize, $r)
      $bp = [N7]::BacktrackPrologue($b, $o2, 0x1400)
      $bpRva = if ($bp -ge 0) { [N7]::OffsetToRva($t, $bp) } else { -1 }
      "    ref rva 0x$($r.ToString('X')) func $(Fx $fn) backtrack $(Fx $bpRva)"
    }
  }
}
Probe 'TickFlush STAT_NetTickFlush' 'STAT_NetTickFlush' 6
Probe 'TickFlush NetDriver::TickFlush' 'NetDriver::TickFlush' 6
Probe 'WelcomePlayer' 'Join succeeded: %s' 6
Probe 'WorldSpawnPlayActor' 'Join failure: %s' 6
Probe 'KickPlayer short' 'KickPlayer' 6
Probe 'KickPlayer ValidationFailure' 'Validation Failure: %s. kicking %s' 6
Probe 'KickPlayer FailedToKick' 'Failed to kick player' 6
Probe 'GetNetMode PREPHYSBONES' 'PREPHYSBONES' 6
Probe 'InternalTryActivateAbility' 'InternalTryActivateAbility called with invalid Handle' 6
Probe 'GiveAbility client' 'GiveAbilityAndActivateOnce called on ability' 6
Probe 'BeaconHost InitHost failed' 'AOnlineBeaconHost::InitHost failed' 6
$patterns = @(
  @('InitListen_50a','4D 8B C8 4C 8B C2 33 D2 FF 90 ? ? ? ? 84 C0 75 ? 80 3D'),
  @('InitListen_fb','4C 8B DC 49 89 5B ? 49 89 73 ? 57 48 83 EC ? 48 8B BC 24'),
  @('TickFlush_427a','48 8B C4 48 89 58 18 55 56 57 41 54 41 55 41 56 41 57 48 8D A8 ? ? ? ? 48 81 EC ? ? ? ? 0F 29 70 B8 0F 29 78 A8'),
  @('TickFlush_427b','48 8B C4 48 89 58 18 55 56 57 41 54 41 55 41 56 41 57 48 8D A8 ? ? ? ? 48 81 EC ? ? ? ? 0F 29 70 B8 0F 29 78 A8 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 44 0F'),
  @('SetWorld_25a','48 8B C4 48 89 58 ? 48 89 70 ? 48 89 78 ? 4C 89 70 ? 41 57 48 83 EC ? 48 8B FA 4C 8D B1 ? ? ? ? 48 8B 91'),
  @('SetWorld_25b','48 89 5C 24 ? 48 89 6C 24 ? 48 89 74 24 ? 57 41 56 41 57 48 83 EC ? 4C 8D B9 ? ? ? ? 48 8B FA'),
  @('GetNetMode_18','48 83 EC 28 48 83 79 ? ? 75 20 48 8B 91 ? ? ? ? 48 85 D2 74 1E 48 8B 02 48 8B CA FF 90'),
  @('GiveAbility_53','40 55 53 56 57 41 54 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 49 8B 40 ? 45 33 E4'),
  @('GiveAbility_50a','48 89 5C 24 ? 48 89 6C 24 ? 56 57 41 56 48 83 EC 20 8B 81'),
  @('GiveAbility_50b','48 89 5C 24 ? 55 56 57 41 56 41 57 48 8B EC 48 83 EC ? 49 8B 40'),
  @('KickPlayer_54a','48 89 5C 24 ? 55 56 57 41 54 41 55 41 56 41 57 48 8D 6C 24 ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 45 ? 45 33 ED 48 8B FA 41 8B DD'),
  @('KickPlayer_54b','48 89 5C 24 ? 55 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 45 33 E4 48 8B F2 41 8B FC'),
  @('PCGVP_fes','48 89 5C 24 ? 48 89 74 24 ? 55 41 56 41 57 48 8B EC 48 83 EC 50 48 8B F2 48 C7 45 ? ? ? ? ? 48 8B 55 D0 4D 8B F0 48 8B D9 45 33 FF E8 ? ? ? ? 84 C0 74 4A 80 BB'),
  @('LPSPA_fes','40 55 53 56 57 41 56 41 57 48 8D 6C 24 ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 45 40 48 8B D9 4D 8B F1 49 8B C9 4D 8B F8 48 8B F2'),
  @('MarkDirty_fes','48 89 5C 24 ? 57 48 83 EC 20 80 B9 ? ? ? ? ? 48 8B FA 48 8B D9 75 4A C6 81'),
  @('RUID_fes','48 89 5C 24 ? 55 56 57 48 8B EC 48 83 EC 40 F6 41 28 40 48 8B FA 48 8B D9 0F 84'),
  @('GiveAbility_fes','48 89 5C 24 ? 56 57 41 56 48 83 EC 20 83 B9 ? ? ? ? ? 49 8B F0 4C 8B F2 48 8B D9 7E 61')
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
'done'
