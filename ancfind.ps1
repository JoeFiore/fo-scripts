$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public class Anc {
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
    public static List<long> FindLeaRefs(byte[] data, long[] t, long strRva) {
        var res = new List<long>();
        int nsec = t.Length / 4;
        long textStart = -1, textSize = 0, textOff = -1;
        for (int s = 0; s < nsec; s++) {
            long vaddr = t[s*4], vsize = t[s*4+1], off = t[s*4+2], raw = t[s*4+3];
            byte[] hdr = new byte[8];
            if (vsize > 100000000) { textStart = vaddr; textSize = vsize; textOff = off; }
        }
        if (textStart < 0) return res;
        int baseOff = (int)textOff;
        for (long i = 0; i + 7 <= textSize; i++) {
            int o = baseOff + (int)i;
            byte b0 = data[o], b1 = data[o+1], b2 = data[o+2];
            if (b0 == 0x48 && b1 == 0x8D && ((b2 & 0xC7) == 0x05)) {
                int disp = BitConverter.ToInt32(data, o+3);
                long insnRva = textStart + i;
                long target = insnRva + 7 + disp;
                if (target == strRva) { res.Add(insnRva); if (res.Count >= 8) return res; }
            }
        }
        return res;
    }
    public static long FuncStart(byte[] data, long off) {
        long lim = off - 0x1200; if (lim < 0) lim = 0;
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
    public static string ReadWStr(byte[] data, long off) {
        var sb = new System.Text.StringBuilder();
        for (int i = 0; i < 60 && off + 2*i + 1 < data.Length; i++) {
            char c = (char)(data[off + 2*i] | (data[off + 2*i + 1] << 8));
            if (c == 0) break;
            if (c < 0x20 || c > 0x7E) { sb.Append('?'); } else sb.Append(c);
        }
        return sb.ToString();
    }
}
"@
$exe30 = 'D:\Ch5S1\Fortnite 28.30\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
$b = [System.IO.File]::ReadAllBytes($exe30)
$t = [Anc]::FindRvaTable($exe30)
Write-Output ("sections: " + ($t.Length/4))
foreach ($probe in @('LoadObject', 'Failed to find object', 'None')) {
    $hits = [Anc]::FindAllStr($b, $probe, 6)
    Write-Output ("=== '" + $probe + "' hits: " + $hits.Count)
    foreach ($h in $hits) {
        $start = $h - 12
        $ws = [Anc]::ReadWStr($b, $h)
        $rva = [Anc]::OffsetToRva($t, $h)
        Write-Output ("  off " + $h + " rva 0x" + $rva.ToString('X') + " str: [" + $ws + "]")
    }
}
Write-Output "DONE"
