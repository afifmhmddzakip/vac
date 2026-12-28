#pragma once

// Defaults for manual/IDE builds of the Alpha cable. The build script generates
// a variant of this header for Beta, Charlie, and Delta.
#ifndef OPENVAC_CABLE_NAME
#define OPENVAC_CABLE_NAME      L"VAC Alpha"
#endif
#ifndef OPENVAC_CABLE_SLUG
#define OPENVAC_CABLE_SLUG      "alpha"
#endif
#ifndef OPENVAC_WAVE_CAPTURE
#define OPENVAC_WAVE_CAPTURE    L"WaveCaptureAlpha"
#endif
#ifndef OPENVAC_TOPO_CAPTURE
#define OPENVAC_TOPO_CAPTURE    L"TopologyCaptureAlpha"
#endif
#ifndef OPENVAC_WAVE_RENDER
#define OPENVAC_WAVE_RENDER     L"WaveRenderAlpha"
#endif
#ifndef OPENVAC_TOPO_RENDER
#define OPENVAC_TOPO_RENDER     L"TopologyRenderAlpha"
#endif
