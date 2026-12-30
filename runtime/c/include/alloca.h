#pragma once

#undef alloca
#define alloca(size) __builtin_alloca(size)
