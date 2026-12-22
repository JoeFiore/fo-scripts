$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class A3 {
    public static long[] FindRvaTable(string path) {
        byte[] b = System.IO.File.ReadAllBytes(path);
        int pe = BitConverter.ToInt32(b, 0x3C);
        int nsec = BitConverter.ToInt16(b, pe + 6);
        int opt = BitConverter.ToInt16(b, pe + 20);
        int ss = pe + 24 + opt;
        var l = new List<long>();
        for (int s = 0; s < nsec; s++) {
            int o = ss + s * 40;
            l.Add(BitConverter.ToInt32(b, o + 12));
            l.Add(BitConverter.ToInt32(b, o + 8));
            l.Add(BitConverter.ToInt32(b, o + 20));
            l.Add(BitConverter.ToInt32(b, o + 16));
        }
        return l.ToArray();
    }
    public static long RvaToOffset(long[] t, long rva) {
        for (int i = 0; i + 3 < t.Length; i += 4)
            if (rva >= t[i] && rva < t[i] + t[i+1] && (rva - t[i]) < t[i+3]) return t[i+2] + (rva - t[i]);
        return -1;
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
    public static long TextStartOff(byte[] data, long[] t, out long ts, out long tsize) {
        ts = -1; tsize = 0;
        for (int i = 0; i + 3 < t.Length; i += 4) {
            if (t[i+1] > 100000000) { ts = t[i]; tsize = t[i+1]; return t[i+2]; }
        }
        return -1;
    }
    public static List<long> FindLeaRefs(byte[] data, long[] t, long strRva, int max) {
        var res = new List<long>();
        long ts, tsize; long textOff = TextStartOff(data, t, out ts, out tsize);
        if (ts < 0) return res;
        int baseOff = (int)textOff;
        for (long i = 0; i + 7 <= tsize; i++) {
            int o = baseOff + (int)i;
            byte b0 = data[o], b1 = data[o+1], b2 = data[o+2];
            if (b0 == 0x48 && b1 == 0x8D && ((b2 & 0xC7) == 0x05)) {
                int disp = BitConverter.ToInt32(data, o+3);
                long insnRva = ts + i;
                long target = insnRva + 7 + disp;
                if (target == strRva) { res.Add(insnRva); if (res.Count >= max) return res; }
            }
        }
        return res;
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
}
"@
$exe30 = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$b = [System.IO.File]::ReadAllBytes($exe30)
$t = [A3]::FindRvaTable($exe30)

# 1. find StaticFindObject-ish strings
foreach ($probe in @('StaticFindObject', 'while serializing object data')) {
    $hits = [A3]::FindAllStr($b, $probe, 8)
    Write-Output ("=== '" + $probe + "' hits: " + $hits.Count)
    foreach ($h in $hits) {
        $rva = [A3]::OffsetToRva($t, $h)
        $ctx = [System.Text.Encoding]::Unicode.GetString($b, [int]($h - 40), 160)
        Write-Output ("  off " + $h + " rva 0x" + $rva.ToString('X') + " ctx: [" + ($ctx -replace '[^\x20-\x7E]', '.') + "]")
    }
}

# 2. LEA refs + function starts for chosen anchors
foreach ($probe in @("Failed to find object '{ClassName} {OuterName}.{ObjectName}'", 'SpawnActor failed because no class was specified')) {
    $so = [A3]::FindOneStr($b, $probe)
    if ($so -lt 0) { Write-Output ("NO STR: " + $probe); continue }
    $srva = [A3]::OffsetToRva($t, $so)
    Write-Output ("=== refscan for rva 0x" + $srva.ToString('X') + " [" + $probe + "]")
    $refs = [A3]::FindLeaRefs($b, $t, $srva, 6)
    Write-Output ("  lea refs: " + $refs.Count)
    foreach ($r in $refs) {
        $fs = [A3]::FuncStart($b, $r)
        if ($fs -ge 0) {
            $fsRva = [A3]::OffsetToRva($t, $fs)
            Write-Output ("  ref rva 0x" + $r.ToString('X') + " funcstart rva 0x" + $fsRva.ToString('X'))
            Write-Output ("    prologue: " + [A3]::Hex($b, $fs, 40))
        }
    }
}
Write-Output "DONE"
