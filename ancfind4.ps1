$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class A4 {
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
    public static long FindOneStr(byte[] data, string s) {
        byte[] pat = System.Text.Encoding.Unicode.GetBytes(s);
        for (long i = 0; i <= data.Length - pat.Length; i++) {
            bool ok = true;
            for (int j = 0; j < pat.Length; j++) { if (data[i+j] != pat[j]) { ok = false; break; } }
            if (ok) return i;
        }
        return -1;
    }
    // text section bounds
    public static long[] TextBounds(long[] t) {
        for (int i = 0; i + 3 < t.Length; i += 4)
            if (t[i+1] > 100000000) return new long[] { t[i+2], t[i+3], t[i] };
        return null;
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
    // collect call targets after lea-refs of a string
    public static void CollectCallTargets(byte[] data, long[] tb, long strRva, Dictionary<long,int> counts, List<long> prologues) {
        var refs = FindLeaRefs(data, tb, strRva, 4);
        foreach (long r in refs) {
            long o = tb[0] + (r - tb[2]);
            long lim = o + 0x400;
            for (long p = o; p < lim && p + 8 < data.Length; p++) {
                if (data[p] == 0x48 && data[p+1] == 0x8D && (data[p+7] == 0xE8 || data[p+7] == 0xE9)) {
                    int rel = BitConverter.ToInt32(data, p+8);
                    long target = r + (p - o) + 12 + rel;
                    if (prologues.Count < 40) { long fs = FuncStart(data, tb[0] + (target - tb[2])); prologues.Add(target); if (target < 0) break; }
                    if (counts.ContainsKey(target)) counts[target]++; else counts[target] = 1;
                    break;
                }
            }
        }
    }
    public static long FuncStart(byte[] data, long off) {
        long lim = off - 0x3000; if (lim < 0) lim = 0;
        for (long i = off; i > lim; i--) {
            if (data[i] == 0xCC && data[i-1] == 0xCC) { long s = i + 1; if (data[s] == 0x90) s++; return s; }
        }
        return -1;
    }
    public static string Hex(byte[] data, long off, int n) {
        var sb = new System.Text.StringBuilder();
        for (int i = 0; i < n && off+i < data.Length; i++) sb.Append(data[off+i].ToString("X2") + " ");
        return sb.ToString();
    }
    // generic wildcard pattern scan: returns list of match offsets
    public static List<long> FindPattern(byte[] data, long[] tb, string pat, int max) {
        var res = new List<long>();
        var toks = pat.Split(' ');
        int n = toks.Length;
        for (long i = 0; i + n <= tsize(tb); i++) {
            bool ok = true;
            for (int j = 0; j < n; j++) {
                if (toks[j] == "?") continue;
                if (data[(int)tb[0] + (int)i + j] != Convert.ToByte(toks[j], 16)) { ok = false; break; }
            }
            if (ok) { res.Add(i); if (res.Count >= max) break; }
        }
        return res;
    }
    static long tsize(long[] tb) { return tb[1]; }
}
"@

$exe30 = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$b = [System.IO.File]::ReadAllBytes($exe30)
$t = [A4]::FindRvaTable($exe30)
$tb = [A4]::TextBounds($t)

Write-Output ("text bounds: baseoff " + $tb[0] + " size " + $tb[1] + " rva 0x" + $tb[2].ToString('X'))

# 1. literal presence checks
foreach ($p in @('STAT_LoadObject', 'AccessNoneNoContext', 'ClientIgnoreLookInput')) {
    $so = [A4]::FindOneStr($b, $p)
    if ($so -ge 0) {
        $rva = [A4]::OffsetToRva($t, $so)
        Write-Output ("literal '" + $p + "' FOUND off " + $so + " rva 0x" + $rva.ToString('X'))
    } else {
        Write-Output ("literal '" + $p + "' absent")
    }
}

# 2. ObjectArray pattern scan (count occurrences, resolve rip-rel targets)
$pat = '48 8B 05 ? ? ? ? 48 8B 0C C8 48 8B 04 D1'
$hits = [A4]::FindPattern($b, $tb, $pat, 10)
Write-Output ("ObjectArrayReference pattern hits: " + $hits.Count)
foreach ($h in $hits) {
    $insnRva = $tb[2] + $h
    $disp = [BitConverter]::ToInt32($b, [int]($tb[0] + $h + 3))
    $target = $insnRva + 7 + $disp
    Write-Output ("  off " + ($tb[0] + $h) + " rva 0x" + $insnRva.ToString('X') + " -> GUObjectArray rva 0x" + $target.ToString('X'))
    Write-Output ("  prologue: " + [A4]::Hex($b, $tb[0] + $h - 8, 24))
}
$pat2 = '48 8B 05 ? ? ? ? 48 8B 0C C8 48 8D 04 D1'
$hits2 = [A4]::FindPattern($b, $tb, $pat2, 10)
Write-Output ("Alternate pattern hits: " + $hits2.Count)
foreach ($h in $hits2) {
    $insnRva = $tb[2] + $h
    $disp = [BitConverter]::ToInt32($b, [int]($tb[0] + $h + 3))
    $target = $insnRva + 7 + $disp
    Write-Output ("  off " + ($tb[0] + $h) + " rva 0x" + $insnRva.ToString('X') + " -> rva 0x" + $target.ToString('X'))
}

# 3. NameConstructor hunt: common call target after lea-of-string
$strings = @('RootComponent','CapsuleComponent','PlayerState','Instigator','RemoteRole','NetDriverName','Owner','Role','bReplicates','Health','OwningPlayer','Weapon','Ammo','SquadId','CharacterMovement','Inventory','Pickup','WeaponData','DefaultWeapon','PlayerPawn')
$counts = @{}
$pros = New-Object System.Collections.Generic.List[long]
foreach ($s in $strings) {
    $so = [A4]::FindOneStr($b, $s)
    if ($so -lt 0) { continue }
    $srva = [A4]::OffsetToRva($t, $so)
    if ($srva -lt 0) { continue }
    [A4]::CollectCallTargets($b, $tb, $srva, $counts, $pros)
}
Write-Output ("namector candidate targets (top 12 by count):")
$rank = $counts.GetEnumerator() | Sort-Object -Property Value -Descending | Select-Object -First 12
foreach ($kv in $rank) {
    Write-Output ("  target rva 0x" + $kv.Key.ToString('X') + " count " + $kv.Value)
}
foreach ($kv in $rank) {
    $off = $tb[0] + ($kv.Key - $tb[2])
    if ($off -ge 0 -and $off -lt $b.Length) {
        Write-Output ("  target 0x" + $kv.Key.ToString('X') + " prologue: " + [A4]::Hex($b, $off, 32))
    }
}
Write-Output "DONE"
