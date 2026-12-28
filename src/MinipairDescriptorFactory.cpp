#include <CableConfig.h>
#include "MinipairDescriptorFactory.h"
#include "MicrophoneWaveProperties.h"
#include "MicrophoneTopologyPropertiesh.h"

#include "SpeakerWaveProperties.h"
#include "SpeakerTopologyProperties.h"


#include "MiniportTopology.h"

MinipairDescriptorFactory::MinipairDescriptorFactory()
{
}
MinipairDescriptorFactory::~MinipairDescriptorFactory()
{
}

ENDPOINT_MINIPAIR MinipairDescriptorFactory::m_MicrophoneTemplate =
{
	DeviceType::CaptureDevice,
	OPENVAC_TOPO_CAPTURE,
	NULL,                                   // no interface template: names are fixed per cable in the INF
	MiniportTopology::Create,
	&MicInTopoMiniportFilterDescriptor,
	0, NULL,                                // Interface properties
	OPENVAC_WAVE_CAPTURE,
	NULL,
	MiniportWaveRT::Create,
	&MicInWaveMiniportFilterDescriptor,
	0, NULL,                                // Interface properties
	MICIN_DEVICE_MAX_CHANNELS,
	MicInPinDeviceFormatsAndModes,
	SIZEOF_ARRAY(MicInPinDeviceFormatsAndModes),
	MicInTopologyPhysicalConnections,
	SIZEOF_ARRAY(MicInTopologyPhysicalConnections),
	ENDPOINT_FLAG_NONE,
	NULL, 0, NULL,                          // audio module settings.
};

ENDPOINT_MINIPAIR MinipairDescriptorFactory::m_SpeakerTemplate =
{
	DeviceType::RenderDevice,
	OPENVAC_TOPO_RENDER,
	NULL,
	MiniportTopology::Create,
	&SpeakerTopoMiniportFilterDescriptor,
	0, NULL,                                // Interface properties
	OPENVAC_WAVE_RENDER,
	NULL,
	MiniportWaveRT::Create,
	&SpeakerWaveMiniportFilterDescriptor,
	0, NULL,                                // Interface properties
	SPEAKER_DEVICE_MAX_CHANNELS,
	SpeakerPinDeviceFormatsAndModes,
	SIZEOF_ARRAY(SpeakerPinDeviceFormatsAndModes),
	SpeakerTopologyPhysicalConnections,
	SIZEOF_ARRAY(SpeakerTopologyPhysicalConnections),
	ENDPOINT_FLAG_NONE,
	NULL, 0, NULL,
};

NTSTATUS MinipairDescriptorFactory::CreateSpeaker(_Outptr_ ENDPOINT_MINIPAIR** pMinipair)
{
	ENDPOINT_MINIPAIR* pNewMinipair = new(NonPagedPoolNx, MINIADAPTER_POOLTAG) ENDPOINT_MINIPAIR;
	if (!pNewMinipair)
	{
		*pMinipair = NULL;
		return STATUS_INSUFFICIENT_RESOURCES;
	}
	*pNewMinipair = m_SpeakerTemplate;
	*pMinipair = pNewMinipair;
	return STATUS_SUCCESS;
}

NTSTATUS MinipairDescriptorFactory::CreateMicrophone(_Outptr_ ENDPOINT_MINIPAIR** pMinipair)
{
	ENDPOINT_MINIPAIR* pNewMinipair = new(NonPagedPoolNx, MINIADAPTER_POOLTAG) ENDPOINT_MINIPAIR;
	if (!pNewMinipair)
	{
		*pMinipair = NULL;
		return STATUS_INSUFFICIENT_RESOURCES;
	}
	*pNewMinipair = m_MicrophoneTemplate;
	*pMinipair = pNewMinipair;
	return STATUS_SUCCESS;
}


