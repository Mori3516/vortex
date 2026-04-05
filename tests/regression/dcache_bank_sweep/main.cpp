#include <algorithm>
#include <chrono>
#include <iostream>
#include <string.h>
#include <unistd.h>
#include <vector>
#include <vortex.h>
#include "common.h"
#include "../profile_utils.h"

#define RT_CHECK(_expr)                                         \
  do {                                                          \
    int _ret = _expr;                                           \
    if (0 == _ret)                                              \
      break;                                                    \
    printf("Error: '%s' returned %d!\n", #_expr, (int)_ret);    \
    cleanup();                                                  \
    exit(-1);                                                   \
  } while (false)

const char* kernel_file = "kernel.vxbin";
uint32_t num_blocks = 64;
uint32_t block_size = 4;
uint32_t tile_dim = 64;
uint32_t stride_words = 4;
uint32_t leading_dim = 64;
uint32_t iters = 128;
uint32_t mode = ACCESS_CONFLICT;

vx_device_h device = nullptr;
vx_buffer_h src_buffer = nullptr;
vx_buffer_h dst_buffer = nullptr;
vx_buffer_h krnl_buffer = nullptr;
vx_buffer_h args_buffer = nullptr;
kernel_arg_t kernel_arg = {};

static void show_usage() {
  std::cout << "Vortex D-cache bank sweep." << std::endl;
  std::cout << "Usage: [-k kernel] [-n blocks] [-b block_size] [-t tile_dim] [-s stride_words] [-l leading_dim] [-i iterations] [-m mode] [-h]" << std::endl;
}

static void parse_args(int argc, char** argv) {
  int c;
  while ((c = getopt(argc, argv, "n:b:t:s:l:i:m:k:h")) != -1) {
    switch (c) {
    case 'n':
      num_blocks = atoi(optarg);
      break;
    case 'b':
      block_size = atoi(optarg);
      break;
    case 't':
      tile_dim = atoi(optarg);
      break;
    case 's':
      stride_words = atoi(optarg);
      break;
    case 'l':
      leading_dim = atoi(optarg);
      break;
    case 'i':
      iters = atoi(optarg);
      break;
    case 'm':
      mode = atoi(optarg);
      break;
    case 'k':
      kernel_file = optarg;
      break;
    case 'h':
      show_usage();
      exit(0);
    default:
      show_usage();
      exit(-1);
    }
  }
}

void cleanup() {
  if (device) {
    vx_mem_free(src_buffer);
    vx_mem_free(dst_buffer);
    vx_mem_free(krnl_buffer);
    vx_mem_free(args_buffer);
    vx_dev_close(device);
  }
}

static TYPE reference_value(uint32_t block_id, uint32_t tid) {
  TYPE acc = 0;
  uint32_t block_base = block_id * kernel_arg.block_span_words;
  for (uint32_t iter = 0; iter < iters; ++iter) {
    for (uint32_t tile = 0; tile < tile_dim; ++tile) {
      uint32_t word_index = dcache_word_index(tile, tid, block_size, stride_words, leading_dim, mode);
      acc += dcache_init_value(block_base + word_index) + (iter + tile + 5u * tid);
    }
  }
  return acc;
}

int main(int argc, char* argv[]) {
  parse_args(argc, argv);

  if (num_blocks == 0 || block_size == 0 || tile_dim == 0 || stride_words == 0 || leading_dim == 0 || iters == 0) {
    std::cout << "Error: all dimensions and iteration counts must be non-zero" << std::endl;
    return -1;
  }

  if (mode > ACCESS_TRANSPOSE) {
    std::cout << "Error: mode must be 0(linear), 1(conflict), or 2(transpose)" << std::endl;
    return -1;
  }

  std::cout << "open device connection" << std::endl;
  RT_CHECK(vx_dev_open(&device));
  RT_CHECK(vx_setup_mem_profiling(device));

  kernel_arg.grid_dim[0] = num_blocks;
  kernel_arg.block_dim[0] = block_size;
  kernel_arg.iters = iters;
  kernel_arg.tile_dim = tile_dim;
  kernel_arg.stride_words = stride_words;
  kernel_arg.leading_dim = leading_dim;
  kernel_arg.mode = mode;

  uint32_t linear_span = tile_dim * block_size;
  uint32_t conflict_span = tile_dim * block_size * stride_words;
  uint32_t transpose_span = (block_size - 1) * leading_dim + (tile_dim - 1) * stride_words + 1;
  kernel_arg.block_span_words = std::max(std::max(linear_span, conflict_span), transpose_span);

  const uint32_t num_outputs = num_blocks * block_size;
  const uint32_t src_words = num_blocks * kernel_arg.block_span_words;
  const uint32_t src_bytes = src_words * sizeof(TYPE);
  const uint32_t dst_bytes = num_outputs * sizeof(TYPE);

  std::vector<TYPE> h_src(src_words);
  std::vector<TYPE> h_dst(num_outputs);
  for (uint32_t i = 0; i < src_words; ++i) {
    h_src[i] = dcache_init_value(i);
  }

  std::cout << "blocks: " << num_blocks << std::endl;
  std::cout << "block size: " << block_size << std::endl;
  std::cout << "tile dim: " << tile_dim << std::endl;
  std::cout << "stride words: " << stride_words << std::endl;
  std::cout << "leading dim: " << leading_dim << std::endl;
  std::cout << "iterations: " << iters << std::endl;
  std::cout << "mode: " << mode << std::endl;
  std::cout << "source words: " << src_words << std::endl;

  std::cout << "allocate device memory" << std::endl;
  RT_CHECK(vx_mem_alloc(device, src_bytes, VX_MEM_READ, &src_buffer));
  RT_CHECK(vx_mem_address(src_buffer, &kernel_arg.src_addr));
  RT_CHECK(vx_mem_alloc(device, dst_bytes, VX_MEM_WRITE, &dst_buffer));
  RT_CHECK(vx_mem_address(dst_buffer, &kernel_arg.dst_addr));

  std::cout << "upload source buffer" << std::endl;
  RT_CHECK(vx_copy_to_dev(src_buffer, h_src.data(), 0, src_bytes));

  std::cout << "Upload kernel binary" << std::endl;
  RT_CHECK(vx_upload_kernel_file(device, kernel_file, &krnl_buffer));

  std::cout << "upload kernel argument" << std::endl;
  RT_CHECK(vx_upload_bytes(device, &kernel_arg, sizeof(kernel_arg_t), &args_buffer));

  auto time_start = std::chrono::high_resolution_clock::now();

  std::cout << "start device" << std::endl;
  RT_CHECK(vx_start(device, krnl_buffer, args_buffer));

  std::cout << "wait for completion" << std::endl;
  RT_CHECK(vx_ready_wait(device, VX_MAX_TIMEOUT));

  auto time_end = std::chrono::high_resolution_clock::now();
  double elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(time_end - time_start).count();
  printf("Elapsed time: %lg ms\n", elapsed);

  std::cout << "download destination buffer" << std::endl;
  RT_CHECK(vx_copy_from_dev(h_dst.data(), dst_buffer, 0, dst_bytes));
  RT_CHECK(vx_dump_bank_profile(device, 0));

  std::cout << "verify result" << std::endl;
  int errors = 0;
  for (uint32_t block_id = 0; block_id < num_blocks; ++block_id) {
    for (uint32_t tid = 0; tid < block_size; ++tid) {
      uint32_t index = block_id * block_size + tid;
      TYPE ref = reference_value(block_id, tid);
      if (h_dst[index] != ref) {
        if (errors < 100) {
          printf("*** error: [%u] expected=%u, actual=%u\n", index, ref, h_dst[index]);
        }
        ++errors;
      }
    }
  }

  std::cout << "cleanup" << std::endl;
  cleanup();

  if (errors != 0) {
    std::cout << "Found " << errors << " errors!" << std::endl;
    std::cout << "FAILED!" << std::endl;
    return errors;
  }

  std::cout << "PASSED!" << std::endl;
  return 0;
}
