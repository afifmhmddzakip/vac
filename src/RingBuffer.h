#pragma once
#include "Globals.h"

// Single-producer/single-consumer frame ring used to move rendered audio from
// the render stream to the paired capture stream of one virtual cable. The
// capture side resamples when the two endpoints run at different sample rates
// (for example 48 kHz render into a 44.1 kHz capture stream).
class RingBuffer
{
private:
	KSPIN_LOCK m_Lock;
	BYTE* m_Buffer;
	SIZE_T m_BufferLength;
	ULONG m_FrameSize;
	SIZE_T m_CapacityFrames;
	SIZE_T m_PrefillFrames;
	SIZE_T m_ReadFrame;
	SIZE_T m_WriteFrame;
	SIZE_T m_CountFrames;
	ULONGLONG m_Phase;
	ULONGLONG m_Step;
	BOOLEAN m_Filling;

	BYTE* FramePtr(SIZE_T frameIndex) const
	{
		return m_Buffer + (frameIndex * m_FrameSize);
	}

public:
	RingBuffer();
	~RingBuffer();

	NTSTATUS Init(SIZE_T bufferSize, ULONG frameSize);
	NTSTATUS Put(_In_reads_bytes_(count) const BYTE* pBytes, _In_ SIZE_T count);
	NTSTATUS Take(
		_Out_writes_bytes_(count) BYTE* pTarget,
		_In_ SIZE_T count,
		_In_ ULONG srcRate,
		_In_ ULONG dstRate,
		_Out_ SIZE_T* readCount);

	SIZE_T GetSize() const { return m_BufferLength; }
	SIZE_T GetAvailableBytes();
	void Clear();
};
