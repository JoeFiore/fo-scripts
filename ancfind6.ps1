$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class A6 {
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
    public static long ForwardPrologue(byte[] data, long off, long span) {
        for (long i = off; i < off + span; i++) {
            if (data[i] == 0x40 && data[i+1] == 0x55) return i;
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
$t = [A6]::FindRvaTable($exe30)
$tb = @(); for ($i = 0; $i -lt $t.Length; $i += 4) { if ($t[$i+1] -gt 100000000) { $tb = @($t[$i+2], $t[$i+3], $t[$i]); break } }

function RvaToOff([long]$rva) { for ($i = 0; $i -lt $t.Length; $i += 4) { if ($rva -ge $t[$i] -and $rva -lt ($t[$i] + $t[$i+1]) -and ($rva - $t[$i]) -lt $t[$i+3]) { return $t[$i+2] + ($rva - $t[$i]) } } return -1 }

# 1. hex dump around the FName ctor call target 0x106609E
$dump = [A6]::Hex($b, (RvaToOff 0x106608E), 96)
Write-Output ("bytes at 0x106608E..+96: " + $dump)

# 2. ProcessEvent via AccessNoneNoContext ref, forward 40 55 within 2000
$lit = [A6]::FindAllStr($b, 'AccessNoneNoContext', 4)
foreach ($o in $lit) {
    $rva = [A6]::OffsetToRva($t, $o)
    $refs = [A6]::FindLeaRefs($b, $tb, $rva, 4)
    Write-Output ("== AccessNoneNoContext rva 0x" + $rva.ToString('X') + " leaRefs " + $refs.Count)
    foreach ($r in $refs) {
        $o2 = $tb[0] + ($r - $tb[2])
        $fp = [A6]::ForwardPrologue($b, $o2, 2000)
        if ($fp -ge 0) {
            Write-Output ("   ref 0x" + $r.ToString('X') + " fwd 40 55 at rva 0x" + [A6]::OffsetToRva($t, $fp).ToString('X') + " (+" + ($fp - $o2) + "B) prologue: " + [A6]::Hex($b, $fp, 24))
        }
    }
}

# 3. MemoryRealloc + NameToString patterns (finish the truncated scan)
$mr = [A6]::FindPattern($b, $tb, '48 89 5C 24 08 48 89 74 24 10 57 48 83 EC ? 48 8B F1 41 8B D8 48 8B 0D ? ? ? ?', 5)
Write-Output ("MemoryRealloc pattern hits: " + $mr.Count)
foreach ($hh in $mr) { Write-Output ("  rva 0x" + ($tb[2] + $hh).ToString('X') + " prologue: " + [A6]::Hex($b, $tb[0] + $hh, 24)) }
$nts = [A6]::FindPattern($b, $tb, '48 89 5C 24 ? 57 48 83 EC 40 83 79 04 00 48 8B DA 48 8B F9', 5)
Write-Output ("NameToString pattern hits: " + $nts.Count)
foreach ($hh in $nts) { Write-Output ("  rva 0x" + ($tb[2] + $hh).ToString('X') + " prologue: " + [A6]::Hex($b, $tb[0] + $hh, 24)) }
Write-Output "DONE"
