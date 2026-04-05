#include <vx_spawn.h>
#include "common.h"

void kernel_body(kernel_arg_t* arg) {
  auto dst_ptr = reinterpret_cast<TYPE*>(arg->dst_addr);
  auto scratch = reinterpret_cast<TYPE*>(__local_mem(arg->local_mem_bytes));

  const uint32_t tid = threadIdx.x;
  const uint32_t block_size = blockDim.x;
  for (uint32_t i = tid; i < arg->local_words; i += block_size) {
    scratch[i] = lmem_init_value(i);
  }

  __syncthreads();

  TYPE acc = 0;
  for (uint32_t iter = 0; iter < arg->iters; ++iter) {
    for (uint32_t tile = 0; tile < arg->tile_dim; ++tile) {
      uint32_t word_index = lmem_word_index(tile, tid, block_size, arg->stride_words, arg->mode, arg->same_addr_read);
      acc += scratch[word_index] + (iter + 3u * tile + tid);
    }
  }

  dst_ptr[blockIdx.x * block_size + tid] = acc;
}

int main() {
  auto arg = (kernel_arg_t*)csr_read(VX_CSR_MSCRATCH);
  return vx_spawn_threads(1, arg->grid_dim, arg->block_dim, (vx_kernel_func_cb)kernel_body, arg);
}
