#include "RingBuffer.h"

#define RING_BUFFER_TAG	'uBiR'
#define RING_PHASE_ONE	0x100000000ULL

RingBuffer::RingBuffer()
	: m_Buffer(NULL), m_BufferLength(0), m_FrameSize(0),
	  m_CapacityFrames(0), m_PrefillFrames(0),
	  m_ReadFrame(0), m_WriteFrame(0), m_CountFrames(0),
	  m_Phase(0), m_Step(RING_PHASE_ONE), m_Filling(TRUE)
{
	KeInitializeSpinLock(&m_Lock);
}

RingBuffer::~RingBuffer()
{
	if (m_Buffer != NULL)
	{
		ExFreePoolWithTag(m_Buffer, RING_BUFFER_TAG);
		m_Buffer = NULL;
	}
}

NTSTATUS RingBuffer::Init(SIZE_T bufferSize, ULONG frameSize)
{
	if (frameSize == 0 || bufferSize < static_cast<SIZE_T>(frameSize) * 2)
	{
		return STATUS_INVALID_PARAMETER;
	}
	if (m_Buffer != NULL)
	{
		ExFreePoolWithTag(m_Buffer, RING_BUFFER_TAG);
		m_Buffer = NULL;
	}

	SIZE_T capacityFrames = bufferSize / frameSize;
	SIZE_T allocBytes = capacityFrames * frameSize;
	BYTE* buffer = static_cast<BYTE*>(ExAllocatePoolWithTag(NonPagedPoolNx, allocBytes, RING_BUFFER_TAG));
	if (buffer == NULL)
	{
		return STATUS_INSUFFICIENT_RESOURCES;
	}

	KIRQL oldIrql;
	KeAcquireSpinLock(&m_Lock, &oldIrql);
	m_Buffer = buffer;
	m_BufferLength = allocBytes;
	m_FrameSize = frameSize;
	m_CapacityFrames = capacityFrames;
	// Wait for roughly half the ring before releasing the first frames. This
	// absorbs normal render/capture timer jitter without adding much latency.
	m_PrefillFrames = capacityFrames / 2;
	if (m_PrefillFrames == 0)
	{
		m_PrefillFrames = 1;
	}
	m_ReadFrame = 0;
	m_WriteFrame = 0;
	m_CountFrames = 0;
	m_Phase = 0;
	m_Step = RING_PHASE_ONE;
	m_Filling = TRUE;
	KeReleaseSpinLock(&m_Lock, oldIrql);

	return STATUS_SUCCESS;
}

NTSTATUS RingBuffer::Put(_In_reads_bytes_(count) const BYTE* pBytes, _In_ SIZE_T count)
{
	if (count == 0)
	{
		return STATUS_SUCCESS;
	}

	KIRQL oldIrql;
	KeAcquireSpinLock(&m_Lock, &oldIrql);

	if (m_Buffer == NULL)
	{
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_DEVICE_NOT_READY;
	}
	if ((count % m_FrameSize) != 0)
	{
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_INVALID_PARAMETER;
	}

	SIZE_T frames = count / m_FrameSize;
	if (frames > m_CapacityFrames)
	{
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_BUFFER_TOO_SMALL;
	}

	NTSTATUS status = STATUS_SUCCESS;
	SIZE_T freeFrames = m_CapacityFrames - m_CountFrames;
	if (frames > freeFrames)
	{
		// Drop the oldest audio so the newest render data is always kept.
		SIZE_T drop = frames - freeFrames;
		m_ReadFrame = (m_ReadFrame + drop) % m_CapacityFrames;
		m_CountFrames -= drop;
		status = STATUS_BUFFER_OVERFLOW;
	}

	SIZE_T firstFrames = min(frames, m_CapacityFrames - m_WriteFrame);
	RtlCopyMemory(FramePtr(m_WriteFrame), pBytes, firstFrames * m_FrameSize);
	if (frames > firstFrames)
	{
		RtlCopyMemory(FramePtr(0), pBytes + (firstFrames * m_FrameSize), (frames - firstFrames) * m_FrameSize);
	}
	m_WriteFrame = (m_WriteFrame + frames) % m_CapacityFrames;
	m_CountFrames += frames;

	if (m_Filling && m_CountFrames >= m_PrefillFrames)
	{
		m_Filling = FALSE;
	}

	KeReleaseSpinLock(&m_Lock, oldIrql);
	return status;
}

NTSTATUS RingBuffer::Take(
	_Out_writes_bytes_(count) BYTE* pTarget,
	_In_ SIZE_T count,
	_In_ ULONG srcRate,
	_In_ ULONG dstRate,
	_Out_ SIZE_T* readCount)
{
	*readCount = 0;
	if (count == 0)
	{
		return STATUS_SUCCESS;
	}

	KIRQL oldIrql;
	KeAcquireSpinLock(&m_Lock, &oldIrql);

	if (m_Buffer == NULL)
	{
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_DEVICE_NOT_READY;
	}
	if ((count % m_FrameSize) != 0)
	{
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_INVALID_PARAMETER;
	}

	SIZE_T outFrames = count / m_FrameSize;

	if (m_Filling || dstRate == 0 || srcRate == 0)
	{
		RtlZeroMemory(pTarget, count);
		*readCount = count;
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_SUCCESS;
	}

	if (srcRate == dstRate)
	{
		// Same clock on both endpoints: straight frame copy.
		m_Phase = 0;
		m_Step = RING_PHASE_ONE;
		SIZE_T toRead = min(outFrames, m_CountFrames);
		if (toRead > 0)
		{
			SIZE_T firstFrames = min(toRead, m_CapacityFrames - m_ReadFrame);
			RtlCopyMemory(pTarget, FramePtr(m_ReadFrame), firstFrames * m_FrameSize);
			if (toRead > firstFrames)
			{
				RtlCopyMemory(pTarget + (firstFrames * m_FrameSize), FramePtr(0), (toRead - firstFrames) * m_FrameSize);
			}
			m_ReadFrame = (m_ReadFrame + toRead) % m_CapacityFrames;
			m_CountFrames -= toRead;
		}
		*readCount = toRead * m_FrameSize;
		KeReleaseSpinLock(&m_Lock, oldIrql);
		return STATUS_SUCCESS;
	}

	// Different sample rates: linear interpolation between adjacent source
	// frames. Both endpoints are 16-bit PCM with the same frame size.
	m_Step = (static_cast<ULONGLONG>(srcRate) << 32) / static_cast<ULONGLONG>(dstRate);
	if (m_Step == 0)
	{
		m_Step = 1;
	}
	const ULONG samplesPerFrame = m_FrameSize / sizeof(INT16);

	for (SIZE_T i = 0; i < outFrames; i++)
	{
		BYTE* pOut = pTarget + (i * m_FrameSize);
		if (m_CountFrames < 2)
		{
			// Wait for fresh render data without advancing the playback cursor.
			RtlZeroMemory(pOut, m_FrameSize);
			continue;
		}

		SIZE_T nextFrame = m_ReadFrame + 1;
		if (nextFrame >= m_CapacityFrames)
		{
			nextFrame = 0;
		}
		const INT16* pFrame0 = reinterpret_cast<const INT16*>(FramePtr(m_ReadFrame));
		const INT16* pFrame1 = reinterpret_cast<const INT16*>(FramePtr(nextFrame));
		INT16* pDst = reinterpret_cast<INT16*>(pOut);
		const INT64 phase = static_cast<INT64>(m_Phase);
		const INT64 invPhase = static_cast<INT64>(RING_PHASE_ONE) - phase;

		for (ULONG s = 0; s < samplesPerFrame; s++)
		{
			INT64 value = (static_cast<INT64>(pFrame0[s]) * invPhase +
				static_cast<INT64>(pFrame1[s]) * phase + 0x80000000LL) >> 32;
			if (value > 32767) value = 32767;
			if (value < -32768) value = -32768;
			pDst[s] = static_cast<INT16>(value);
		}

		m_Phase += m_Step;
		ULONGLONG wholeFrames = m_Phase >> 32;
		m_Phase &= 0xFFFFFFFFULL;
		while (wholeFrames > 0 && m_CountFrames > 0)
		{
			m_ReadFrame++;
			if (m_ReadFrame >= m_CapacityFrames)
			{
				m_ReadFrame = 0;
			}
			m_CountFrames--;
			wholeFrames--;
		}
	}

	*readCount = count;
	KeReleaseSpinLock(&m_Lock, oldIrql);
	return STATUS_SUCCESS;
}

SIZE_T RingBuffer::GetAvailableBytes()
{
	KIRQL oldIrql;
	KeAcquireSpinLock(&m_Lock, &oldIrql);
	SIZE_T available = m_Filling ? 0 : (m_CountFrames * m_FrameSize);
	KeReleaseSpinLock(&m_Lock, oldIrql);
	return available;
}

void RingBuffer::Clear()
{
	KIRQL oldIrql;
	KeAcquireSpinLock(&m_Lock, &oldIrql);
	m_ReadFrame = 0;
	m_WriteFrame = 0;
	m_CountFrames = 0;
	m_Phase = 0;
	m_Step = RING_PHASE_ONE;
	m_Filling = TRUE;
	KeReleaseSpinLock(&m_Lock, oldIrql);
}
