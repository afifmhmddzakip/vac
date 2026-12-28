using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

internal static class Program
{
    private const int WAVE_FORMAT_PCM = 1;
    private const int CALLBACK_NULL = 0;
    private const int WHDR_DONE = 0x1;
    private const int WHDR_PREPARED = 0x2;
    private const int SAMPLE_RATE = 48000;
    private const int CHANNELS = 2;
    private const int BITS = 16;
    private const int BLOCK_ALIGN = CHANNELS * BITS / 8;
    private const int BYTES_PER_SEC = SAMPLE_RATE * BLOCK_ALIGN;
    private const double TONE_HZ = 1000.0;

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct WAVEFORMATEX
    {
        public ushort wFormatTag;
        public ushort nChannels;
        public uint nSamplesPerSec;
        public uint nAvgBytesPerSec;
        public ushort nBlockAlign;
        public ushort wBitsPerSample;
        public ushort cbSize;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct WAVEHDR
    {
        public IntPtr lpData;
        public uint dwBufferLength;
        public uint dwBytesRecorded;
        public IntPtr dwUser;
        public uint dwFlags;
        public uint dwLoops;
        public IntPtr lpNext;
        public IntPtr reserved;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WAVEOUTCAPS
    {
        public ushort wMid;
        public ushort wPid;
        public uint vDriverVersion;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szPname;
        public uint dwFormats;
        public ushort wChannels;
        public ushort wReserved1;
        public uint dwSupport;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WAVEINCAPS
    {
        public ushort wMid;
        public ushort wPid;
        public uint vDriverVersion;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szPname;
        public uint dwFormats;
        public ushort wChannels;
        public ushort wReserved1;
    }

    [DllImport("winmm.dll")] private static extern uint waveOutGetNumDevs();
    [DllImport("winmm.dll", CharSet = CharSet.Unicode)] private static extern uint waveOutGetDevCapsW(UIntPtr uDeviceID, out WAVEOUTCAPS pwoc, uint cbwoc);
    [DllImport("winmm.dll")] private static extern uint waveOutOpen(out IntPtr phwo, uint uDeviceID, ref WAVEFORMATEX pwfx, IntPtr dwCallback, IntPtr dwInstance, uint fdwOpen);
    [DllImport("winmm.dll")] private static extern uint waveOutPrepareHeader(IntPtr hwo, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveOutWrite(IntPtr hwo, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveOutReset(IntPtr hwo);
    [DllImport("winmm.dll")] private static extern uint waveOutUnprepareHeader(IntPtr hwo, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveOutClose(IntPtr hwo);

    [DllImport("winmm.dll")] private static extern uint waveInGetNumDevs();
    [DllImport("winmm.dll", CharSet = CharSet.Unicode)] private static extern uint waveInGetDevCapsW(UIntPtr uDeviceID, out WAVEINCAPS pwic, uint cbwic);
    [DllImport("winmm.dll")] private static extern uint waveInOpen(out IntPtr phwi, uint uDeviceID, ref WAVEFORMATEX pwfx, IntPtr dwCallback, IntPtr dwInstance, uint fdwOpen);
    [DllImport("winmm.dll")] private static extern uint waveInPrepareHeader(IntPtr hwi, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveInAddBuffer(IntPtr hwi, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveInStart(IntPtr hwi);
    [DllImport("winmm.dll")] private static extern uint waveInStop(IntPtr hwi);
    [DllImport("winmm.dll")] private static extern uint waveInReset(IntPtr hwi);
    [DllImport("winmm.dll")] private static extern uint waveInUnprepareHeader(IntPtr hwi, IntPtr pwh, uint cbwh);
    [DllImport("winmm.dll")] private static extern uint waveInClose(IntPtr hwi);

    private sealed class OutDev
    {
        public int Index;
        public string Name;
        public override string ToString() { return Index + ": " + Name; }
    }

    private sealed class InDev
    {
        public int Index;
        public string Name;
        public override string ToString() { return Index + ": " + Name; }
    }

    private sealed class Result
    {
        public string Render;
        public string Capture;
        public double MaxToneAmp;
        public double MaxRms;
        public int PeakAbs;
        public int BuffersWithData;
        public long CapturedBytes;
        public double AvgToneAmp; // amplitude while tone is active (top buffers)
    }

    private static List<OutDev> EnumOut()
    {
        var list = new List<OutDev>();
        var caps = new WAVEOUTCAPS();
        uint cb = (uint)Marshal.SizeOf(typeof(WAVEOUTCAPS));
        uint n = waveOutGetNumDevs();
        for (int i = 0; i < (int)n; i++)
        {
            uint r = waveOutGetDevCapsW((UIntPtr)(uint)i, out caps, cb);
            list.Add(new OutDev { Index = i, Name = r == 0 ? (caps.szPname ?? "") : "<caps error " + r + ">" });
        }
        return list;
    }

    private static List<InDev> EnumIn()
    {
        var list = new List<InDev>();
        var caps = new WAVEINCAPS();
        uint cb = (uint)Marshal.SizeOf(typeof(WAVEINCAPS));
        uint n = waveInGetNumDevs();
        for (int i = 0; i < (int)n; i++)
        {
            uint r = waveInGetDevCapsW((UIntPtr)(uint)i, out caps, cb);
            list.Add(new InDev { Index = i, Name = r == 0 ? (caps.szPname ?? "") : "<caps error " + r + ">" });
        }
        return list;
    }

    private static readonly string[] CableNames = { "Alpha", "Beta", "Charlie", "Delta" };

    private static OutDev FindPrimaryRender(List<OutDev> list, string cable)
    {
        string needle = "VAC " + cable;
        foreach (var d in list)
        {
            if (d.Name.IndexOf(needle, StringComparison.OrdinalIgnoreCase) >= 0 &&
                d.Name.IndexOf("Output", StringComparison.OrdinalIgnoreCase) < 0)
                return d;
        }
        return null;
    }

    private static InDev FindCapture(List<InDev> list, string cable)
    {
        // Windows exposes the capture endpoint as "Microphone (VAC <Cable>)".
        string plain = "VAC " + cable;
        string suffixed = plain + " Output";
        foreach (var d in list)
        {
            if (d.Name.IndexOf(suffixed, StringComparison.OrdinalIgnoreCase) >= 0)
                return d;
        }
        foreach (var d in list)
        {
            if (d.Name.IndexOf(plain, StringComparison.OrdinalIgnoreCase) >= 0)
                return d;
        }
        return null;
    }

    private static byte[] BuildTone(int durationMs, double frequency, double amplitude)
    {
        int frames = (int)((long)SAMPLE_RATE * durationMs / 1000);
        byte[] data = new byte[frames * BLOCK_ALIGN];
        int fadeFrames = SAMPLE_RATE / 50; // 20 ms
        for (int i = 0; i < frames; i++)
        {
            double env = 1.0;
            if (i < fadeFrames) env = (double)i / fadeFrames;
            else if (i > frames - fadeFrames) env = (double)(frames - 1 - i) / fadeFrames;
            short s = (short)Math.Round(Math.Sin(2.0 * Math.PI * frequency * i / SAMPLE_RATE) * amplitude * env * 32767.0);
            int o = i * BLOCK_ALIGN;
            data[o] = (byte)(s & 0xFF);
            data[o + 1] = (byte)((s >> 8) & 0xFF);
            data[o + 2] = data[o];
            data[o + 3] = data[o + 1];
        }
        return data;
    }

    private static void AnalyzeBuffer(byte[] data, int len, double toneHz, out double toneAmp, out double rms, out int peakAbs)
    {
        int frames = len / BLOCK_ALIGN;
        if (frames <= 0)
        {
            toneAmp = 0; rms = 0; peakAbs = 0;
            return;
        }
        // Goertzel on the left channel at the test tone.
        double k = toneHz * frames / SAMPLE_RATE;
        double w = 2.0 * Math.PI * k / frames;
        double coeff = 2.0 * Math.Cos(w);
        double s0 = 0, s1 = 0, s2 = 0;
        double sumSq = 0;
        int peak = 0;
        for (int i = 0; i < frames; i++)
        {
            int o = i * BLOCK_ALIGN;
            short l = (short)(data[o] | (data[o + 1] << 8));
            short r = (short)(data[o + 2] | (data[o + 3] << 8));
            s0 = l + coeff * s1 - s2;
            s2 = s1;
            s1 = s0;
            sumSq += (double)l * l + (double)r * r;
            int al = Math.Abs((int)l), ar = Math.Abs((int)r);
            if (al > peak) peak = al;
            if (ar > peak) peak = ar;
        }
        double power = s1 * s1 + s2 * s2 - coeff * s1 * s2;
        if (power < 0) power = 0;
        toneAmp = 2.0 * Math.Sqrt(power) / frames;
        rms = Math.Sqrt(sumSq / (2.0 * frames));
        peakAbs = peak;
    }

    private static Result RunLoop(OutDev render, InDev capture, int toneMs = 2200)
    {
        var res = new Result { Render = render.Name, Capture = capture.Name };
        WAVEFORMATEX fmt = new WAVEFORMATEX();
        fmt.wFormatTag = WAVE_FORMAT_PCM;
        fmt.nChannels = CHANNELS;
        fmt.nSamplesPerSec = SAMPLE_RATE;
        fmt.nAvgBytesPerSec = BYTES_PER_SEC;
        fmt.nBlockAlign = BLOCK_ALIGN;
        fmt.wBitsPerSample = BITS;
        fmt.cbSize = 0;

        const int capBufMs = 250;
        const int capBufCount = 14; // 3.5 s of capture queue
        int capBufBytes = BYTES_PER_SEC * capBufMs / 1000;
        int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));

        IntPtr hwi = IntPtr.Zero;
        uint rc;
        rc = waveInOpen(out hwi, (uint)capture.Index, ref fmt, IntPtr.Zero, IntPtr.Zero, CALLBACK_NULL);
        if (rc != 0) { Console.WriteLine("WAVEIN_OPEN_FAILED rc=" + rc + " " + capture.Name); return res; }

        var capDataPtrs = new IntPtr[capBufCount];
        var capHdrPtrs = new IntPtr[capBufCount];
        try
        {
            for (int i = 0; i < capBufCount; i++)
            {
                capDataPtrs[i] = Marshal.AllocHGlobal(capBufBytes);
                capHdrPtrs[i] = Marshal.AllocHGlobal(hdrSize);
                for (int b = 0; b < hdrSize; b++) Marshal.WriteByte(capHdrPtrs[i], b, 0);
                WAVEHDR h = new WAVEHDR();
                h.lpData = capDataPtrs[i];
                h.dwBufferLength = (uint)capBufBytes;
                Marshal.StructureToPtr(h, capHdrPtrs[i], false);
                uint pr = waveInPrepareHeader(hwi, capHdrPtrs[i], (uint)hdrSize);
                if (pr != 0) Console.WriteLine("WAVEIN_PREPARE_FAILED rc=" + pr + " buf=" + i);
                uint ab = waveInAddBuffer(hwi, capHdrPtrs[i], (uint)hdrSize);
                if (ab != 0) Console.WriteLine("WAVEIN_ADDBUFFER_FAILED rc=" + ab + " buf=" + i);
            }

            uint st = waveInStart(hwi);
            if (st != 0) { Console.WriteLine("WAVEIN_START_FAILED rc=" + st); }
            Thread.Sleep(200);

            // Play the 1 kHz sine on the render endpoint.
            byte[] tone = BuildTone(toneMs, TONE_HZ, 0.4);
            IntPtr hwo = IntPtr.Zero;
            uint orc = waveOutOpen(out hwo, (uint)render.Index, ref fmt, IntPtr.Zero, IntPtr.Zero, CALLBACK_NULL);
            if (orc != 0)
            {
                Console.WriteLine("WAVEOUT_OPEN_FAILED rc=" + orc + " " + render.Name);
            }
            else
            {
                IntPtr outData = Marshal.AllocHGlobal(tone.Length);
                IntPtr outHdr = Marshal.AllocHGlobal(hdrSize);
                try
                {
                    Marshal.Copy(tone, 0, outData, tone.Length);
                    for (int b = 0; b < hdrSize; b++) Marshal.WriteByte(outHdr, b, 0);
                    WAVEHDR oh = new WAVEHDR();
                    oh.lpData = outData;
                    oh.dwBufferLength = (uint)tone.Length;
                    Marshal.StructureToPtr(oh, outHdr, false);
                    uint por = waveOutPrepareHeader(hwo, outHdr, (uint)hdrSize);
                    if (por != 0) Console.WriteLine("WAVEOUT_PREPARE_FAILED rc=" + por);
                    uint wr = waveOutWrite(hwo, outHdr, (uint)hdrSize);
                    if (wr != 0) Console.WriteLine("WAVEOUT_WRITE_FAILED rc=" + wr);
                    Thread.Sleep(toneMs + 700);
                    WAVEHDR done = (WAVEHDR)Marshal.PtrToStructure(outHdr, typeof(WAVEHDR));
                    Console.WriteLine("  render-done=" + ((done.dwFlags & WHDR_DONE) != 0) + " flags=0x" + done.dwFlags.ToString("X"));
                    waveOutReset(hwo);
                    waveOutUnprepareHeader(hwo, outHdr, (uint)hdrSize);
                }
                finally
                {
                    waveOutClose(hwo);
                    Marshal.FreeHGlobal(outHdr);
                    Marshal.FreeHGlobal(outData);
                }
            }

            // Finish draining the capture queue.
            Thread.Sleep(500);
            waveInStop(hwi);
            waveInReset(hwi);
            Thread.Sleep(150);

            var toneAmps = new List<double>();
            for (int i = 0; i < capBufCount; i++)
            {
                WAVEHDR ch = (WAVEHDR)Marshal.PtrToStructure(capHdrPtrs[i], typeof(WAVEHDR));
                int bytes = (int)Math.Min(ch.dwBytesRecorded, ch.dwBufferLength);
                if (bytes <= 0) continue;
                byte[] buf = new byte[bytes];
                Marshal.Copy(capDataPtrs[i], buf, 0, bytes);
                double ta, rm; int pk;
                AnalyzeBuffer(buf, bytes, TONE_HZ, out ta, out rm, out pk);
                res.BuffersWithData++;
                res.CapturedBytes += bytes;
                if (ta > res.MaxToneAmp) res.MaxToneAmp = ta;
                if (rm > res.MaxRms) res.MaxRms = rm;
                if (pk > res.PeakAbs) res.PeakAbs = pk;
                toneAmps.Add(ta);
                Console.WriteLine("  buf" + i.ToString("00") + " bytes=" + bytes + " toneAmp=" + ta.ToString("F1") + " rms=" + rm.ToString("F1") + " peak=" + pk);
                if (ch.dwBytesRecorded != ch.dwBufferLength)
                    Console.WriteLine("    note: bytesRecorded=" + ch.dwBytesRecorded + " bufferLength=" + ch.dwBufferLength + " flags=0x" + ch.dwFlags.ToString("X"));
            }
            // Mean of the four loudest tone buffers (steady-state transmitted level).
            toneAmps.Sort();
            double sum = 0; int n = 0;
            for (int i = toneAmps.Count - 1; i >= 0 && n < 4; i--, n++) sum += toneAmps[i];
            res.AvgToneAmp = n > 0 ? sum / n : 0;
        }
        finally
        {
            for (int i = 0; i < capBufCount; i++)
            {
                if (capHdrPtrs[i] != IntPtr.Zero)
                {
                    waveInUnprepareHeader(hwi, capHdrPtrs[i], (uint)hdrSize);
                    Marshal.FreeHGlobal(capHdrPtrs[i]);
                }
                if (capDataPtrs[i] != IntPtr.Zero) Marshal.FreeHGlobal(capDataPtrs[i]);
            }
            waveInClose(hwi);
        }
        return res;
    }

    private static int Main(string[] args)
    {
        Console.WriteLine("=== OpenVAC Alpha/Beta/Charlie/Delta MME loopback test ===");
        Console.WriteLine("Date: " + DateTime.Now.ToString("o"));
        Console.WriteLine("Test tone: " + TONE_HZ + " Hz stereo PCM 48 kHz 16-bit, 0.4 FS (about 13107 peak)");
        Console.WriteLine();
        List<OutDev> outs = EnumOut();
        List<InDev> ins = EnumIn();
        Console.WriteLine("Render devices (WAVE_MAPPER is not counted):");
        foreach (var d in outs) Console.WriteLine("  " + d);
        Console.WriteLine("Capture devices:");
        foreach (var d in ins) Console.WriteLine("  " + d);
        Console.WriteLine();

        var primary = new OutDev[CableNames.Length];
        var capture = new InDev[CableNames.Length];
        bool missing = false;
        for (int i = 0; i < CableNames.Length; i++)
        {
            primary[i] = FindPrimaryRender(outs, CableNames[i]);
            capture[i] = FindCapture(ins, CableNames[i]);
            Console.WriteLine("Cable " + CableNames[i] + ":");
            Console.WriteLine("  primary=" + (primary[i] == null ? "<none>" : primary[i].Name));
            Console.WriteLine("  capture=" + (capture[i] == null ? "<none>" : capture[i].Name));
            if (primary[i] == null || capture[i] == null) missing = true;
        }
        Console.WriteLine();
        if (missing)
        {
            Console.WriteLine("RESULT: FAIL (missing endpoints)");
            return 2;
        }

        bool pass = true;
        const double loopbackMinToneAmp = 3000.0;
        const double crosstalkMaxToneAmp = 300.0;
        const double crosstalkMaxRms = 500.0;

        for (int i = 0; i < CableNames.Length; i++)
        {
            Console.WriteLine("--- Test: " + CableNames[i] + " primary render -> " + CableNames[i] + " capture (loopback) ---");
            Result r = RunLoop(primary[i], capture[i]);
            bool ok = r.MaxToneAmp >= loopbackMinToneAmp;
            Console.WriteLine("RESULT " + CableNames[i] + "Loopback: " + (ok ? "PASS" : "FAIL") +
                " maxToneAmp=" + r.MaxToneAmp.ToString("F1") +
                " avgTopToneAmp=" + r.AvgToneAmp.ToString("F1") +
                " maxRms=" + r.MaxRms.ToString("F1") +
                " peakAbs=" + r.PeakAbs +
                " buffers=" + r.BuffersWithData +
                " bytes=" + r.CapturedBytes);
            pass &= ok;
            Console.WriteLine();
        }

        for (int i = 0; i < CableNames.Length; i++)
        {
            for (int j = 0; j < CableNames.Length; j++)
            {
                if (i == j) continue;
                Console.WriteLine("--- Test: " + CableNames[i] + " render -> " + CableNames[j] + " capture (isolation / crosstalk) ---");
                Result r = RunLoop(primary[i], capture[j]);
                bool ok = r.MaxToneAmp <= crosstalkMaxToneAmp && r.MaxRms <= crosstalkMaxRms;
                Console.WriteLine("RESULT " + CableNames[i] + "To" + CableNames[j] + "Crosstalk: " +
                    (ok ? "PASS (silent)" : "FAIL (signal leaked)") +
                    " maxToneAmp=" + r.MaxToneAmp.ToString("F1") +
                    " maxRms=" + r.MaxRms.ToString("F1") +
                    " peakAbs=" + r.PeakAbs +
                    " buffers=" + r.BuffersWithData +
                    " bytes=" + r.CapturedBytes);
                pass &= ok;
                Console.WriteLine();
            }
        }

        Console.WriteLine("OVERALL: " + (pass ? "PASS" : "FAIL"));
        return pass ? 0 : 1;
    }
}
