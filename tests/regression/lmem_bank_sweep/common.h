#ifndef _COMMON_H_
#define _COMMON_H_

#include <stdint.h>

typedef uint32_t TYPE;

enum access_mode_t {
  ACCESS_LINEAR = 0,
  ACCESS_CONFLICT = 1,
  ACCESS_BROADCAST = 2,
};

typedef struct {
  uint32_t grid_dim[1];
  uint32_t block_dim[1];
  uint32_t iters;
  uint32_t tile_dim;
  uint32_t stride_words;
  uint32_t mode;
  uint32_t same_addr_read;
  uint32_t local_words;
  uint32_t local_mem_bytes;
  uint64_t dst_addr;
} kernel_arg_t;

static inline uint32_t lmem_word_index(uint32_t tile,
                                       uint32_t tid,
                                       uint32_t block_size,
                                       uint32_t stride_words,
                                       uint32_t mode,
                                       uint32_t same_addr_read) {
  if (same_addr_read != 0 || mode == ACCESS_BROADCAST) {
    return tile * stride_words;
  }

  switch (mode) {
  case ACCESS_LINEAR:
    return tile * block_size + tid;
  case ACCESS_CONFLICT:
  default:
    return tile * block_size * stride_words + tid * stride_words;
  }
}

static inline TYPE lmem_init_value(uint32_t word_index) {
  return 7u + word_index * 17u;
}

#endif
