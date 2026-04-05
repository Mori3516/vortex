#ifndef _COMMON_H_
#define _COMMON_H_

#include <stdint.h>

typedef uint32_t TYPE;

enum access_mode_t {
  ACCESS_LINEAR = 0,
  ACCESS_CONFLICT = 1,
  ACCESS_TRANSPOSE = 2,
};

typedef struct {
  uint32_t grid_dim[1];
  uint32_t block_dim[1];
  uint32_t iters;
  uint32_t tile_dim;
  uint32_t stride_words;
  uint32_t leading_dim;
  uint32_t mode;
  uint32_t block_span_words;
  uint64_t src_addr;
  uint64_t dst_addr;
} kernel_arg_t;

static inline uint32_t dcache_word_index(uint32_t tile,
                                         uint32_t tid,
                                         uint32_t block_size,
                                         uint32_t stride_words,
                                         uint32_t leading_dim,
                                         uint32_t mode) {
  switch (mode) {
  case ACCESS_LINEAR:
    return tile * block_size + tid;
  case ACCESS_TRANSPOSE:
    return tid * leading_dim + tile * stride_words;
  case ACCESS_CONFLICT:
  default:
    return tile * block_size * stride_words + tid * stride_words;
  }
}

static inline TYPE dcache_init_value(uint32_t global_word_index) {
  return 11u + global_word_index * 9u;
}

#endif
