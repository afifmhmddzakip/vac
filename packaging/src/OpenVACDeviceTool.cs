// OpenOpenVACDeviceTool - root-enumerated media device helper for OpenVAC packages.
// Built with the .NET Framework 4.x csc.exe.
//
// Commands:
//   install <inf-path> <hardware-id> [device-description]
//   remove  <hardware-id>
//   status  <hardware-id>
//
// Exit codes: 0 = success, 1 = error, 2 = no matching device (remove/status).

using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

internal static class OpenVACDeviceTool
{
    private static readonly IntPtr InvalidHandleValue = new IntPtr(-1);
    private const int ErrorNoMoreItems = 259;
    private const int ErrorInsufficientBuffer = 122;
    private const int CrSuccess = 0;

    private const uint DigcfAllClasses = 0x00000004;
    private const uint SpdrpHardwareId = 0x00000001;
    private const uint DicdGenerateId = 0x00000001;
    private const uint DifRemove = 0x00000005;
    private const uint DifRegisterDevice = 0x00000019;
    private const uint DiRemoveStateGlobal = 0x00000001;
    private const uint InstallFlagForce = 0x00000001;
    private const uint CmRemoveNoRestart = 0x00000002;

    [StructLayout(LayoutKind.Sequential)]
    private struct SP_DEVINFO_DATA
    {
        public uint cbSize;
        public Guid ClassGuid;
        public uint DevInst;
        public IntPtr Reserved;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SP_CLASSINSTALL_HEADER
    {
        public uint cbSize;
        public uint InstallFunction;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct SP_REMOVEDEVICE_PARAMS
    {
        public SP_CLASSINSTALL_HEADER ClassInstallHeader;
        public uint Scope;
        public uint HwProfile;
    }

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiGetClassDevsW")]
    private static extern IntPtr SetupDiGetClassDevs(IntPtr classGuid, string enumerator, IntPtr hwndParent, uint flags);

    [DllImport("setupapi.dll", SetLastError = true)]
    private static extern bool SetupDiDestroyDeviceInfoList(IntPtr deviceInfoSet);

    [DllImport("setupapi.dll", SetLastError = true)]
    private static extern bool SetupDiEnumDeviceInfo(IntPtr deviceInfoSet, uint memberIndex, ref SP_DEVINFO_DATA deviceInfoData);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiGetDeviceRegistryPropertyW")]
    private static extern bool SetupDiGetDeviceRegistryProperty(
        IntPtr deviceInfoSet,
        ref SP_DEVINFO_DATA deviceInfoData,
        uint property,
        out uint propertyRegDataType,
        byte[] propertyBuffer,
        uint propertyBufferSize,
        out uint requiredSize);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiGetDeviceInstanceIdW")]
    private static extern bool SetupDiGetDeviceInstanceId(
        IntPtr deviceInfoSet,
        ref SP_DEVINFO_DATA deviceInfoData,
        StringBuilder deviceInstanceId,
        uint deviceInstanceIdSize,
        out uint requiredSize);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiGetINFClassW")]
    private static extern bool SetupDiGetINFClass(
        string infName,
        out Guid classGuid,
        StringBuilder className,
        uint classNameSize,
        out uint requiredSize);

    [DllImport("setupapi.dll", SetLastError = true)]
    private static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid classGuid, IntPtr hwndParent);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiCreateDeviceInfoW")]
    private static extern bool SetupDiCreateDeviceInfo(
        IntPtr deviceInfoSet,
        string deviceName,
        ref Guid classGuid,
        string deviceDescription,
        IntPtr hwndParent,
        uint creationFlags,
        ref SP_DEVINFO_DATA deviceInfoData);

    [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "SetupDiSetDeviceRegistryPropertyW")]
    private static extern bool SetupDiSetDeviceRegistryProperty(
        IntPtr deviceInfoSet,
        ref SP_DEVINFO_DATA deviceInfoData,
        uint property,
        byte[] propertyBuffer,
        uint propertyBufferSize);

    [DllImport("setupapi.dll", SetLastError = true)]
    private static extern bool SetupDiCallClassInstaller(uint installFunction, IntPtr deviceInfoSet, ref SP_DEVINFO_DATA deviceInfoData);

    [DllImport("setupapi.dll", SetLastError = true)]
    private static extern bool SetupDiSetClassInstallParams(
        IntPtr deviceInfoSet,
        ref SP_DEVINFO_DATA deviceInfoData,
        ref SP_REMOVEDEVICE_PARAMS classInstallParams,
        uint classInstallParamsSize);

    [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true, EntryPoint = "UpdateDriverForPlugAndPlayDevicesW")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UpdateDriverForPlugAndPlayDevices(
        IntPtr hwndParent,
        string hardwareId,
        string fullInfPath,
        uint installFlags,
        out int rebootRequired);

    [DllImport("cfgmgr32.dll")]
    private static extern int CM_Get_DevNode_Status(out uint status, out uint problemNumber, uint devInst, uint flags);

    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)]
    private static extern int CM_Locate_DevNodeW(out uint devInst, string deviceId, uint flags);

    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)]
    private static extern int CM_Query_And_Remove_SubTreeW(
        uint ancestor,
        out uint vetoType,
        StringBuilder vetoName,
        uint nameLength,
        uint flags);

    private sealed class DeviceEntry
    {
        public string InstanceId;
        public SP_DEVINFO_DATA Data;
        public bool Present;
    }

    private static int Main(string[] args)
    {
        try
        {
            if (args.Length < 2)
            {
                PrintUsage();
                return 1;
            }

            string command = args[0].ToLowerInvariant();
            if (command == "install")
            {
                if (args.Length < 3) { PrintUsage(); return 1; }
                string description = args.Length >= 4 ? args[3] : "OpenVAC Virtual Audio Cable";
                return Install(args[1], args[2], description);
            }
            if (command == "remove") return Remove(args[1]);
            if (command == "status") return Status(args[1]);

            PrintUsage();
            return 1;
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("ERROR: " + ex.Message);
            return 1;
        }
    }

    private static void PrintUsage()
    {
        Console.Error.WriteLine("Usage:");
        Console.Error.WriteLine("  OpenVACDeviceTool.exe install <inf-path> <hardware-id> [device-description]");
        Console.Error.WriteLine("  OpenVACDeviceTool.exe remove  <hardware-id>");
        Console.Error.WriteLine("  OpenVACDeviceTool.exe status  <hardware-id>");
    }

    private static List<DeviceEntry> FindMatchingDevices(string hardwareId)
    {
        var found = new List<DeviceEntry>();
        IntPtr set = SetupDiGetClassDevs(IntPtr.Zero, null, IntPtr.Zero, DigcfAllClasses);
        if (set == InvalidHandleValue)
            throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiGetClassDevs failed.");

        try
        {
            for (uint index = 0; ; index++)
            {
                var data = new SP_DEVINFO_DATA();
                data.cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVINFO_DATA));
                if (!SetupDiEnumDeviceInfo(set, index, ref data))
                {
                    int err = Marshal.GetLastWin32Error();
                    if (err == ErrorNoMoreItems) break;
                    throw new Win32Exception(err, "SetupDiEnumDeviceInfo failed.");
                }

                string[] ids = GetHardwareIds(set, ref data);
                bool match = false;
                for (int i = 0; i < ids.Length; i++)
                {
                    if (string.Equals(ids[i], hardwareId, StringComparison.OrdinalIgnoreCase))
                    {
                        match = true;
                        break;
                    }
                }
                if (!match) continue;

                string instanceId = GetInstanceId(set, ref data);
                uint status, problem;
                bool present = CM_Get_DevNode_Status(out status, out problem, data.DevInst, 0) == CrSuccess;

                var entry = new DeviceEntry();
                entry.InstanceId = instanceId;
                entry.Data = data;
                entry.Present = present;
                found.Add(entry);
            }
        }
        finally
        {
            SetupDiDestroyDeviceInfoList(set);
        }
        return found;
    }

    private static string[] GetHardwareIds(IntPtr set, ref SP_DEVINFO_DATA data)
    {
        byte[] buffer = new byte[1024];
        uint type, required;
        bool ok = SetupDiGetDeviceRegistryProperty(set, ref data, SpdrpHardwareId, out type, buffer, (uint)buffer.Length, out required);
        if (!ok)
        {
            int err = Marshal.GetLastWin32Error();
            if (err != ErrorInsufficientBuffer || required == 0) return new string[0];
            buffer = new byte[required];
            ok = SetupDiGetDeviceRegistryProperty(set, ref data, SpdrpHardwareId, out type, buffer, (uint)buffer.Length, out required);
            if (!ok) return new string[0];
        }

        int byteCount = (int)Math.Min(required, (uint)buffer.Length);
        if (byteCount <= 0) return new string[0];
        string value = Encoding.Unicode.GetString(buffer, 0, byteCount).TrimEnd('\0');
        return value.Split(new char[] { '\0' }, StringSplitOptions.RemoveEmptyEntries);
    }

    private static string GetInstanceId(IntPtr set, ref SP_DEVINFO_DATA data)
    {
        var sb = new StringBuilder(512);
        uint required;
        if (!SetupDiGetDeviceInstanceId(set, ref data, sb, (uint)sb.Capacity, out required))
        {
            if (Marshal.GetLastWin32Error() != ErrorInsufficientBuffer || required == 0)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiGetDeviceInstanceId failed.");
            sb = new StringBuilder((int)required + 1);
            if (!SetupDiGetDeviceInstanceId(set, ref data, sb, (uint)sb.Capacity, out required))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiGetDeviceInstanceId failed.");
        }
        return sb.ToString();
    }

    private static int Install(string infPath, string hardwareId, string description)
    {
        infPath = System.IO.Path.GetFullPath(infPath);
        if (!System.IO.File.Exists(infPath))
            throw new FileNotFoundException("INF file not found: " + infPath);

        List<DeviceEntry> existing = FindMatchingDevices(hardwareId);
        if (existing.Count > 1)
            Console.WriteLine("WARNING: {0} existing device nodes already use {1}.", existing.Count, hardwareId);

        IntPtr createSet = IntPtr.Zero;
        SP_DEVINFO_DATA createdData = new SP_DEVINFO_DATA();
        bool created = false;

        try
        {
            if (existing.Count == 0)
            {
                Guid classGuid;
                var className = new StringBuilder(256);
                uint required;
                if (!SetupDiGetINFClass(infPath, out classGuid, className, (uint)className.Capacity, out required))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiGetINFClass failed for " + infPath);

                createSet = SetupDiCreateDeviceInfoList(ref classGuid, IntPtr.Zero);
                if (createSet == InvalidHandleValue)
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiCreateDeviceInfoList failed.");

                createdData.cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVINFO_DATA));
                if (!SetupDiCreateDeviceInfo(createSet, className.ToString(), ref classGuid, description, IntPtr.Zero, DicdGenerateId, ref createdData))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiCreateDeviceInfo failed.");

                byte[] hardwareIdBytes = Encoding.Unicode.GetBytes(hardwareId + "\0\0");
                if (!SetupDiSetDeviceRegistryProperty(createSet, ref createdData, SpdrpHardwareId, hardwareIdBytes, (uint)hardwareIdBytes.Length))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiSetDeviceRegistryProperty(HARDWAREID) failed.");

                if (!SetupDiCallClassInstaller(DifRegisterDevice, createSet, ref createdData))
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not register the root-enumerated device node.");

                created = true;
                string createdInstance = GetInstanceId(createSet, ref createdData);
                string createdIds = string.Join(", ", GetHardwareIds(createSet, ref createdData));
                Console.WriteLine("Created root-enumerated device node " + createdInstance + " [" + createdIds + "].");
            }

            int rebootRequired;
            bool ok = UpdateDriverForPlugAndPlayDevices(
                IntPtr.Zero,
                hardwareId,
                infPath,
                InstallFlagForce,
                out rebootRequired);

            if (!ok)
            {
                int err = Marshal.GetLastWin32Error();
                if (created)
                {
                    // Do not leave a bare root node behind if driver installation fails.
                    TryRemoveNode(createSet, ref createdData, GetInstanceId(createSet, ref createdData));
                }
                throw new Win32Exception(err, "UpdateDriverForPlugAndPlayDevices failed (Win32 error " + err + ").");
            }

            Console.WriteLine("Driver installed for " + hardwareId + ".");
            Console.WriteLine("REBOOT_REQUIRED=" + (rebootRequired != 0 ? "1" : "0"));
            return 0;
        }
        finally
        {
            if (createSet != IntPtr.Zero && createSet != InvalidHandleValue)
                SetupDiDestroyDeviceInfoList(createSet);
        }
    }

    private static int Remove(string hardwareId)
    {
        int removed = 0;
        int failed = 0;
        var handled = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        // Re-enumerate after each removal so index shifts cannot skip a node.
        // Instance IDs already attempted are skipped in case Windows leaves a
        // node pending removal until the next reboot.
        while (true)
        {
            IntPtr set = SetupDiGetClassDevs(IntPtr.Zero, null, IntPtr.Zero, DigcfAllClasses);
            if (set == InvalidHandleValue)
                throw new Win32Exception(Marshal.GetLastWin32Error(), "SetupDiGetClassDevs failed.");

            string currentInstance = null;
            SP_DEVINFO_DATA currentData = new SP_DEVINFO_DATA();
            bool attempt = false;
            try
            {
                for (uint index = 0; ; index++)
                {
                    var data = new SP_DEVINFO_DATA();
                    data.cbSize = (uint)Marshal.SizeOf(typeof(SP_DEVINFO_DATA));
                    if (!SetupDiEnumDeviceInfo(set, index, ref data))
                    {
                        int err = Marshal.GetLastWin32Error();
                        if (err == ErrorNoMoreItems) break;
                        throw new Win32Exception(err, "SetupDiEnumDeviceInfo failed.");
                    }

                    string[] ids = GetHardwareIds(set, ref data);
                    bool match = false;
                    for (int i = 0; i < ids.Length; i++)
                    {
                        if (string.Equals(ids[i], hardwareId, StringComparison.OrdinalIgnoreCase)) { match = true; break; }
                    }
                    if (!match) continue;

                    string instanceId = GetInstanceId(set, ref data);
                    if (handled.Contains(instanceId)) continue;

                    currentInstance = instanceId;
                    currentData = data;
                    attempt = true;
                    break;
                }

                if (attempt)
                {
                    handled.Add(currentInstance);
                    if (TryRemoveNode(set, ref currentData, currentInstance))
                    {
                        Console.WriteLine("Removed " + currentInstance + ".");
                        removed++;
                    }
                    else
                    {
                        int err = Marshal.GetLastWin32Error();
                        Console.Error.WriteLine("ERROR: Could not remove " + currentInstance + " (Win32 error " + err + ").");
                        failed++;
                    }
                }
            }
            finally
            {
                SetupDiDestroyDeviceInfoList(set);
            }

            if (!attempt || failed > 0) break;
        }

        if (failed > 0) return 1;
        if (removed == 0)
        {
            Console.WriteLine("No device nodes found for " + hardwareId + ".");
            return 2;
        }
        return 0;
    }

    private static bool TryRemoveNode(IntPtr set, ref SP_DEVINFO_DATA data, string instanceId)
    {
        var installParams = new SP_REMOVEDEVICE_PARAMS();
        installParams.ClassInstallHeader.cbSize = (uint)Marshal.SizeOf(typeof(SP_CLASSINSTALL_HEADER));
        installParams.ClassInstallHeader.InstallFunction = DifRemove;
        installParams.Scope = DiRemoveStateGlobal;
        installParams.HwProfile = 0;

        if (SetupDiSetClassInstallParams(set, ref data, ref installParams, (uint)Marshal.SizeOf(typeof(SP_REMOVEDEVICE_PARAMS))) &&
            SetupDiCallClassInstaller(DifRemove, set, ref data))
            return true;

        // Fallback for nodes that the class installer would not remove.
        uint devInst;
        if (CM_Locate_DevNodeW(out devInst, instanceId, 0) == CrSuccess)
        {
            uint vetoType;
            int cr = CM_Query_And_Remove_SubTreeW(devInst, out vetoType, null, 0, CmRemoveNoRestart);
            if (cr == CrSuccess) return true;
        }
        return false;
    }

    private static int Status(string hardwareId)
    {
        List<DeviceEntry> devices = FindMatchingDevices(hardwareId);
        if (devices.Count == 0)
        {
            Console.WriteLine("No device nodes found for " + hardwareId + ".");
            return 2;
        }
        foreach (DeviceEntry entry in devices)
            Console.WriteLine("{0} present={1}", entry.InstanceId, entry.Present ? "yes" : "no");
        return 0;
    }
}
