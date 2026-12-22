$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class A5 {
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
    public static List<long> FindLeaRefs(byte[] data, long[] tb, long strRva, int max) {
        var res = new List<long>();
        long baseOff = tb[0], tsize = tb[1], ts = tb[2];
        for (long i = 0; i + 7 <= tsize; i++) {
            int o = (int)(baseOff + i);
            if (data[o] == 0x48 && data[o+1] == 0x8D && ((data[o+2] & 0xC7) == 0x05)) {
                int disp = BitConverter.ToInt32(data, o+3);
                long target = ts + i + 7 + disp;
                if (target == strRva) { res.Add(ts + i); if (res.Count >= max) return res; }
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
    public static long BackwardPrologue(byte[] data, long off) {
        long lim = off - 0x1000; if (lim < 0) lim = 0;
        for (long i = off; i > lim; i--) {
            if (data[i] == 0x40 && data[i+1] == 0x55) return i;
            if (data[i] == 0x48 && data[i+1] == 0x8B && data[i+2] == 0xC4) return i;
        }
        return -1;
    }
    public static long FNameCtorFromRef(byte[] data, long off) {
        for (long i = off; i < off + 1000; i++) {
            if (data[i] == 0x48 && data[i+1] == 0x8D && (data[i+7] == 0xE8 || data[i+7] == 0xE9)) {
                int rel = BitConverter.ToInt32(data, (int)(i+8));
                return off + 5 + rel;
            }
        }
        return -1;
    }
    public static string Hex(byte[] data, long off, int n) {
        var sb = new System.Text.StringBuilder();
        for (int i = 0; i < n && off+i < data.Length; i++) sb.Append(data[off+i].ToString("X2") + " ");
        return sb.ToString();
    }
}
"@
$exe30 = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$b = [System.IO.File]::ReadAllBytes($exe30)
$t = [A5]::FindRvaTable($exe30)
$tb = @(); for ($i = 0; $i -lt $t.Length; $i += 4) { if ($t[$i+1] -gt 100000000) { $tb = @($t[$i+2], $t[$i+3], $t[$i]); break } }

function RefScan([string]$s) {
    $lit = [A5]::FindAllStr($b, $s, 6)
    Write-Output ("== '" + $s + "' literals: " + $lit.Count)
    foreach ($o in $lit) {
        $rva = [A5]::OffsetToRva($t, $o)
        $refs = [A5]::FindLeaRefs($b, $tb, $rva, 4)
        Write-Output ("  lit rva 0x" + $rva.ToString('X') + " leaRefs " + $refs.Count)
        foreach ($r in $refs) {
            $pro = [A5]::BackwardPrologue($b, $tb[0] + ($r - $tb[2]))
            Write-Output ("   ref 0x" + $r.ToString('X') + " backpro " + $(if ($pro -ge 0) { "0x" + [A5]::OffsetToRva($t, $pro).ToString('X') + " (" + ($r - [A5]::OffsetToRva($t, $pro)) + "B) " + [A5]::Hex($b, $pro, 24) } else { "none" }))
        }
    }
    return $lit
}

# StaticLoadObject anchor fallback (UE <5.4 route): the PostLoad warning string exists in 28.30
$lit = RefScan 'Calling StaticLoadObject("%s", "%s", "%s") during PostLoad of %s is illegal and will crash in a cooked runtime'

# FName ctor via ClientIgnoreLookInput
$cli = [A5]::FindAllStr($b, 'ClientIgnoreLookInput', 6)
foreach ($o in $cli) {
    $rva = [A5]::OffsetToRva($t, $o)
    $refs = [A5]::FindLeaRefs($b, $tb, $rva, 4)
    Write-Output ("== ClientIgnoreLookInput rva 0x" + $rva.ToString('X') + " leaRefs " + $refs.Count)
    foreach ($r in $refs) {
        $o2 = $tb[0] + ($r - $tb[2])
        $fc = [A5]::FNameCtorFromRef($b, $o2)
        if ($fc -ge 0) {
            Write-Output ("   ref 0x" + $r.ToString('X') + " FNameCtor call -> rva 0x" + [A5]::OffsetToRva($t, $fc).ToString('X') + " prologue: " + [A5]::Hex($b, $fc, 24))
        } else { Write-Output ("   ref 0x" + $r.ToString('X') + " no lea+call in 1000B") }
    }
}

# SpawnActor via STAT_SpawnActorTime (Erbium >=4.27 route)
RefScan 'STAT_SpawnActorTime'
# and via the failed-class string, all occurrences
RefScan 'SpawnActor failed because no class was specified'

# StaticFindObjectFast check-string route
RefScan 'while serializing object data or garbage collecting'

# pattern checks
$staticFindPatterns = @(
 '48 89 74 24 ? 48 89 7C 24 ? 55 41 54 41 55 41 56 41 57 48 8B EC 48 83 EC ? 4C 8B E9 48 8D 4D',
 '48 89 5C 24 ? 48 89 74 24 ? 55 41 54 41 55 41 56 41 57 48 8B EC 48 83 EC ? 4C 8B E9',
 '48 89 5C 24 ? 55 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 83 FA FF'
)
foreach ($p in $staticFindPatterns) {
    $h = [A5]::FindPattern($b, $tb, $p, 5)
    Write-Output ("SFO pattern hits " + $h.Count + " [" + $p.Substring(0, [Math]::Min(40, $p.Length)) + "...]")
    foreach ($hh in $h) {
        $rva = $tb[2] + $hh
        Write-Output ("  rva 0x" + $rva.ToString('X') + " prologue: " + [A5]::Hex($b, $tb[0] + $hh, 28))
    }
}
$loadPatterns = @(
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 8B 85 ? ? ? ? 33 FF 8B 35',
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? B8 ? ? ? ? E8 ? ? ? ? 48 2B E0 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 8B 85',
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 8B 85 ? ? ? ? 45 33 FF 4C 8B B5 ? ? ? ? 49 8B D8',
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 8B 85 ? ? ? ? 45 33 E4 4C 8B B5 ? ? ? ? 49 8B D8',
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 8B 85 ? ? ? ? 45 33 FF 48 8B B5 ? ? ? ? 49 8B D8',
 '40 55 53 56 57 41 54 41 55 41 56 41 57 48 8D AC 24 ? ? ? ? 48 81 EC ? ? ? ? 48 8B 05 ? ? ? ? 48 33 C4 48 89 85 ? ? ? ? 48 8B 85 ? ? ? ? 33 FF 4C 8B B5 ? ? ? ? 49 8B D8'
)
foreach ($p in $loadPatterns) {
    $h = [A5]::FindPattern($b, $tb, $p, 5)
    Write-Output ("SLO pattern hits " + $h.Count + " [" + $p.Substring(0, [Math]::Min(40, $p.Length)) + "...]")
    foreach ($hh in $h) {
        $rva = $tb[2] + $hh
        Write-Output ("  rva 0x" + $rva.ToString('X') + " prologue: " + [A5]::Hex($b, $tb[0] + $hh, 28))
    }
}
$mr = [A5]::FindPattern($b, $tb, '48 89 5C 24 08 48 89 74 24 10 57 48 83 EC ? 48 8B F1 41 8B D8 48 8B 0D ? ? ? ?', 5)
Write-Output ("MemoryRealloc pattern hits: " + $mr.Count)
foreach ($hh in $mr) { Write-Output ("  rva 0x" + ($tb[2] + $hh).ToString('X')) }
$nts = [A5]::FindPattern($b, $tb, '48 89 5C 24 ? 57 48 83 EC 40 83 79 04 00 48 8B DA 48 8B F9', 5)
Write-Output ("NameToString pattern hits: " + $nts.Count)
foreach ($hh in $nts) { Write-Output ("  rva 0x" + ($tb[2] + $hh).ToString('X')) }
Write-Output "DONE"
