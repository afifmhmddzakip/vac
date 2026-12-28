#include <CableConfig.h>
#include "AdapterCommon.h"

#include "RegistryHelper.h"
#include "SubdeviceHelper.h"
#include "MinipairDescriptorFactory.h"
#include "MiniportWaveRT.h"

AdapterCommon::~AdapterCommon()
{
	PAGED_CODE();
	DPF_ENTER(("[CAdapterCommon::~CAdapterCommon]"));

	SAFE_RELEASE(m_pPortClsEtwHelper);

	if (m_pDeviceHelper)
	{
		// Release any cached port/miniport references before freeing the helper.
		m_pDeviceHelper->Clean();
		m_pDeviceHelper->~SubdeviceHelper();
		ExFreePoolWithTag(m_pDeviceHelper, MINIADAPTER_POOLTAG);
		m_pDeviceHelper = NULL;
	}
	if (m_pCapturePair)
	{
		ExFreePoolWithTag(m_pCapturePair, MINIADAPTER_POOLTAG);
		m_pCapturePair = NULL;
	}
	if (m_pRenderPair)
	{
		ExFreePoolWithTag(m_pRenderPair, MINIADAPTER_POOLTAG);
		m_pRenderPair = NULL;
	}
}

/*
	Creates a new AdapterCommon
	Arguments:

	  Unknown -

	  UnknownOuter -

	  PoolType
*/
NTSTATUS AdapterCommon::Create
(
	_Out_       PUNKNOWN *              Unknown,
	_In_        REFCLSID,
	_In_opt_    PUNKNOWN                UnknownOuter,
	_When_((PoolType & NonPagedPoolMustSucceed) != 0,
		__drv_reportError("Must succeed pool allocations are forbidden. "
			"Allocation failures cause a system crash"))
	_In_        POOL_TYPE               PoolType,
	_In_		PDEVICE_OBJECT DeviceObject,
	_In_		PIRP StartupIrp
)
{
	PAGED_CODE();
	DPF_ENTER(("[CAdapterCommon::Create]"));
	ASSERT(Unknown);
	ASSERT(StartupIrp);

	NTSTATUS ntStatus;

	//
	// Allocate an adapter object. Each device instance owns its own adapter,
	// endpoint pair, and loopback ring buffer.
	//
	AdapterCommon* p = new(PoolType, MINIADAPTER_POOLTAG) AdapterCommon(UnknownOuter);
	if (p == NULL)
	{
		ntStatus = STATUS_INSUFFICIENT_RESOURCES;
		DPF(D_TERSE, ("NewAdapterCommon failed, 0x%x", ntStatus));
		return ntStatus;
	}

	// CUnknown starts at reference count zero; hold one reference so that a
	// failed Init can be unwound with Release().
	p->AddRef();

	ntStatus = p->Init(StartupIrp, DeviceObject);
	if (!NT_SUCCESS(ntStatus))
	{
		DPF(D_TERSE, ("Error initializing Adapter, 0x%x", ntStatus));
		p->Release();
		return ntStatus;
	}

	//
	// Success: hand our single reference to the caller.
	//
	*Unknown = PUNKNOWN((IAdapterCommon*)(p));
	return STATUS_SUCCESS;
} // NewAdapterCommon


/*
	Initialize the Adapter.
*/
NTSTATUS __stdcall AdapterCommon::Init(IRP* StartupIrp, PDEVICE_OBJECT DeviceObject)
{
	PAGED_CODE();
	DPF_ENTER(("[CAdapterCommon::Init]"));
	ASSERT(DeviceObject);

	NTSTATUS        ntStatus = STATUS_SUCCESS;

	m_pDeviceObject = DeviceObject;
	m_pDeviceHelper = new(NonPagedPoolNx, MINIADAPTER_POOLTAG) SubdeviceHelper(this);
	if (!m_pDeviceHelper)
	{
		return STATUS_INSUFFICIENT_RESOURCES;
	}

	ntStatus = PcGetPhysicalDeviceObject(DeviceObject, &m_pPhysicalDeviceObject);
	if (!NT_SUCCESS(ntStatus))
	{
		DPF(D_TERSE, ("PcGetPhysicalDeviceObject failed, 0x%x", ntStatus));
		return ntStatus;
	}

	ntStatus = InstallVirtualCable(StartupIrp);
	if (!NT_SUCCESS(ntStatus))
	{
		DPF(D_TERSE, ("InstallVirtualCable failed, 0x%x", ntStatus));
		return ntStatus;
	}

	return STATUS_SUCCESS;
}

NTSTATUS AdapterCommon::InstallVirtualCable(IRP * irp)
{
	NTSTATUS ntStatus = STATUS_SUCCESS;
	IUnknown* unknownMic = NULL;
	IUnknown* unknownSpeaker = NULL;
	MiniportWaveRT* microphone = NULL;
	MiniportWaveRT* speaker = NULL;

	ntStatus = InstallVirtualMic(irp, &unknownMic);
	if (!NT_SUCCESS(ntStatus))
	{
		DPF(D_TERSE, ("InstallVirtualMic failed, 0x%x", ntStatus));
		goto Exit;
	}
	ntStatus = InstallVirtualSpeaker(irp, &unknownSpeaker);
	if (!NT_SUCCESS(ntStatus))
	{
		DPF(D_TERSE, ("InstallVirtualSpeaker failed, 0x%x", ntStatus));
		goto Exit;
	}

	ntStatus = unknownMic->QueryInterface(IID_MiniportWaveRT, (PVOID*)&microphone);
	if (!NT_SUCCESS(ntStatus)) goto Exit;
	ntStatus = unknownSpeaker->QueryInterface(IID_MiniportWaveRT, (PVOID*)&speaker);
	if (!NT_SUCCESS(ntStatus)) goto Exit;

	microphone->SetPairedMiniport(speaker);
	ntStatus = STATUS_SUCCESS;

Exit:
	SAFE_RELEASE(speaker);
	SAFE_RELEASE(microphone);
	SAFE_RELEASE(unknownSpeaker);
	SAFE_RELEASE(unknownMic);
	return ntStatus;
}

NTSTATUS AdapterCommon::InstallVirtualMic(IRP* Irp, IUnknown** unknownMiniport)
{
	PAGED_CODE();

	ENDPOINT_MINIPAIR* pCaptureMiniport = NULL;
	NTSTATUS ntStatus = MinipairDescriptorFactory::CreateMicrophone(&pCaptureMiniport);
	if (!NT_SUCCESS(ntStatus))
	{
		return ntStatus;
	}
	m_pCapturePair = pCaptureMiniport;
	ntStatus = m_pDeviceHelper->InstallMinipair(Irp, pCaptureMiniport, NULL, NULL, NULL, NULL, unknownMiniport);
	if (!NT_SUCCESS(ntStatus) || *unknownMiniport == NULL)
	{
		return NT_SUCCESS(ntStatus) ? STATUS_UNSUCCESSFUL : ntStatus;
	}
	return STATUS_SUCCESS;
}

NTSTATUS AdapterCommon::InstallVirtualSpeaker(IRP* Irp, IUnknown** unknownMiniport)
{
	PAGED_CODE();

	ENDPOINT_MINIPAIR* pRenderMiniport = NULL;
	NTSTATUS ntStatus = MinipairDescriptorFactory::CreateSpeaker(&pRenderMiniport);
	if (!NT_SUCCESS(ntStatus))
	{
		return ntStatus;
	}
	m_pRenderPair = pRenderMiniport;
	ntStatus = m_pDeviceHelper->InstallMinipair(Irp, pRenderMiniport, NULL, NULL, NULL, NULL, unknownMiniport);
	if (!NT_SUCCESS(ntStatus) || *unknownMiniport == NULL)
	{
		return NT_SUCCESS(ntStatus) ? STATUS_UNSUCCESSFUL : ntStatus;
	}
	return STATUS_SUCCESS;
}



STDMETHODIMP AdapterCommon::NonDelegatingQueryInterface
(
	_In_ REFIID                      Interface,
	_COM_Outptr_ PVOID *        Object
)
/*++

Routine Description:

  QueryInterface routine for AdapterCommon

Arguments:

  Interface -

  Object -

Return Value:

  NT status code.

--*/
{
	PAGED_CODE();

	ASSERT(Object);

	if (IsEqualGUIDAligned(Interface, IID_IUnknown))
	{
		*Object = PVOID(PUNKNOWN((IAdapterCommon*)(this)));
	}
	else if (IsEqualGUIDAligned(Interface, IID_IAdapterCommon))
	{
		*Object = PVOID((IAdapterCommon*)(this));
	}
	else if (IsEqualGUIDAligned(Interface, IID_IAdapterPowerManagement))
	{
		*Object = PVOID(PADAPTERPOWERMANAGEMENT(this));
	}
	else
	{
		*Object = NULL;
	}

	if (*Object)
	{
		PUNKNOWN(*Object)->AddRef();
		return STATUS_SUCCESS;
	}

	return STATUS_INVALID_PARAMETER;
} // NonDelegatingQueryInterface

PDEVICE_OBJECT __stdcall AdapterCommon::GetDeviceObject(void)
{
	return m_pDeviceObject;
}

PDEVICE_OBJECT __stdcall AdapterCommon::GetPhysicalDeviceObject(void)
{
	return m_pPhysicalDeviceObject;
}

#pragma code_seg()
NTSTATUS __stdcall AdapterCommon::WriteEtwEvent(EPcMiniportEngineEvent miniportEventType, ULONGLONG ullData1, ULONGLONG ullData2, ULONGLONG ullData3, ULONGLONG ullData4)
{
	NTSTATUS ntStatus = STATUS_SUCCESS;

	if (m_pPortClsEtwHelper)
	{
		ntStatus = m_pPortClsEtwHelper->MiniportWriteEtwEvent(miniportEventType, ullData1, ullData2, ullData3, ullData4);
	}
	return ntStatus;
}

#pragma code_seg("PAGE")
void __stdcall AdapterCommon::SetEtwHelper(PPORTCLSETWHELPER _pPortClsEtwHelper)
{
	PAGED_CODE();

	SAFE_RELEASE(m_pPortClsEtwHelper);

	m_pPortClsEtwHelper = _pPortClsEtwHelper;

	if (m_pPortClsEtwHelper)
	{
		m_pPortClsEtwHelper->AddRef();
	}
}

void __stdcall AdapterCommon::Cleanup()
{
	PAGED_CODE();
	DPF_ENTER(("[AdapterCommon::Cleanup]"));

	if (m_pDeviceHelper) m_pDeviceHelper->Clean();
}
