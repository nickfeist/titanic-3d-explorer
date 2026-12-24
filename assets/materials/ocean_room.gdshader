shader_type spatial;
render_mode cull_disabled;
// The same sea from a room's window. Without the hole for the hull it costs 0.4 ms less.

#define ROOM
#include "ocean_sea.gdshaderinc"
