#pragma once
#include "Globals.h"

#include "EndpointMinipair.h"


class MinipairDescriptorFactory
{
private:
	static ENDPOINT_MINIPAIR m_MicrophoneTemplate;
	static ENDPOINT_MINIPAIR m_SpeakerTemplate;

	MinipairDescriptorFactory();
	~MinipairDescriptorFactory();
public:
	static NTSTATUS CreateSpeaker(_Outptr_ ENDPOINT_MINIPAIR ** pMinipair);
	static NTSTATUS CreateMicrophone(_Outptr_ ENDPOINT_MINIPAIR** pMinipair);
	
};

