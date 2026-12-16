/*******************************************************************************
 * Copyright (c) 2008-2023 The Khronos Group Inc.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *    http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 ******************************************************************************/

/* Verbatim from Khronos OpenCL-Headers v2023.12.14 (Apache-2.0).
 * Source: https://github.com/KhronosGroup/OpenCL-Headers
 * Bundled for opencl_webos: webOS NDK sysroot has no OpenCL headers. */

#ifndef __CL_PLATFORM_H
#define __CL_PLATFORM_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* scalar types */
typedef int8_t         cl_char;
typedef uint8_t        cl_uchar;
typedef int16_t        cl_short;
typedef uint16_t       cl_ushort;
typedef int32_t        cl_int;
typedef uint32_t       cl_uint;
typedef int64_t        cl_long;
typedef uint64_t       cl_ulong;
typedef uint16_t       cl_half;
typedef float          cl_float;
typedef double         cl_double;

typedef cl_uint        cl_bool;         /* WARNING!  Unlike cl_ types in cl.h, cl_bool is not guaranteed to be the same size as the bool in kernels. */
typedef cl_ulong       cl_bitfield;
typedef cl_ulong       cl_properties;
typedef cl_bitfield    cl_device_type;
typedef cl_uint        cl_platform_info;
typedef cl_uint        cl_device_info;
typedef cl_bitfield    cl_device_fp_config;
typedef cl_uint        cl_device_mem_cache_type;
typedef cl_uint        cl_device_local_mem_type;
typedef cl_bitfield    cl_device_exec_capabilities;
typedef cl_bitfield    cl_device_svm_capabilities;
typedef cl_bitfield    cl_command_queue_properties;
typedef intptr_t       cl_device_partition_property;
typedef cl_bitfield    cl_device_affinity_domain;

typedef intptr_t       cl_context_properties;
typedef cl_uint        cl_context_info;
typedef cl_bitfield    cl_queue_properties;
typedef cl_uint        cl_command_queue_info;
typedef cl_uint        cl_channel_order;
typedef cl_uint        cl_channel_type;
typedef cl_bitfield    cl_mem_flags;
typedef cl_bitfield    cl_svm_mem_flags;
typedef cl_uint        cl_mem_object_type;
typedef cl_uint        cl_mem_info;
typedef cl_bitfield    cl_mem_migration_flags;
typedef cl_uint        cl_image_info;
typedef cl_uint        cl_buffer_create_type;
typedef cl_uint        cl_addressing_mode;
typedef cl_uint        cl_filter_mode;
typedef cl_uint        cl_sampler_info;
typedef cl_bitfield    cl_map_flags;
typedef intptr_t       cl_pipe_properties;
typedef cl_uint        cl_pipe_info;
typedef cl_uint        cl_program_info;
typedef cl_uint        cl_program_build_info;
typedef cl_uint        cl_program_binary_type;
typedef cl_int         cl_build_status;
typedef cl_uint        cl_kernel_info;
typedef cl_uint        cl_kernel_arg_info;
typedef cl_uint        cl_kernel_arg_address_qualifier;
typedef cl_uint        cl_kernel_arg_access_qualifier;
typedef cl_bitfield    cl_kernel_arg_type_qualifier;
typedef cl_uint        cl_kernel_work_group_info;
typedef cl_uint        cl_kernel_sub_group_info;
typedef cl_uint        cl_event_info;
typedef cl_uint        cl_command_type;
typedef cl_uint        cl_profiling_info;
typedef cl_bitfield    cl_sampler_properties;
typedef cl_uint        cl_kernel_exec_info;
typedef cl_bitfield    cl_device_atomic_capabilities;
typedef cl_bitfield    cl_device_device_enqueue_capabilities;
typedef cl_uint        cl_khronos_vendor_id;
typedef cl_uint        cl_version;
typedef cl_bitfield    cl_mem_properties;
typedef cl_uint        cl_version_khr;

/* Error codes */
#define CL_SUCCESS                                  0
#define CL_DEVICE_NOT_FOUND                         -1
#define CL_DEVICE_NOT_AVAILABLE                     -2
#define CL_COMPILER_NOT_AVAILABLE                   -3
#define CL_MEM_OBJECT_ALLOCATION_FAILURE            -4
#define CL_OUT_OF_RESOURCES                         -5
#define CL_OUT_OF_HOST_MEMORY                       -6
#define CL_PROFILING_INFO_NOT_AVAILABLE             -7
#define CL_MEM_COPY_OVERLAP                         -8
#define CL_IMAGE_FORMAT_MISMATCH                    -9
#define CL_IMAGE_FORMAT_NOT_SUPPORTED               -10
#define CL_BUILD_PROGRAM_FAILURE                    -11
#define CL_MAP_FAILURE                              -12
#define CL_MISALIGNED_SUB_BUFFER_OFFSET             -13
#define CL_EXEC_STATUS_ERROR_FOR_EVENTS_IN_WAIT_LIST -14
#define CL_COMPILE_PROGRAM_FAILURE                  -15
#define CL_LINKER_NOT_AVAILABLE                     -16
#define CL_LINK_PROGRAM_FAILURE                     -17
#define CL_DEVICE_PARTITION_FAILED                  -18
#define CL_KERNEL_ARG_INFO_NOT_AVAILABLE            -19
#define CL_INVALID_VALUE                            -30
#define CL_INVALID_DEVICE_TYPE                      -31
#define CL_INVALID_PLATFORM                         -32
#define CL_INVALID_DEVICE                           -33
#define CL_INVALID_CONTEXT                          -34
#define CL_INVALID_QUEUE_PROPERTIES                 -35
#define CL_INVALID_COMMAND_QUEUE                    -36
#define CL_INVALID_HOST_PTR                         -37
#define CL_INVALID_MEM_OBJECT                       -38
#define CL_INVALID_IMAGE_FORMAT_DESCRIPTOR          -39
#define CL_INVALID_IMAGE_SIZE                       -40
#define CL_INVALID_SAMPLER                          -41
#define CL_INVALID_BINARY                           -42
#define CL_INVALID_BUILD_OPTIONS                    -43
#define CL_INVALID_PROGRAM                          -44
#define CL_INVALID_PROGRAM_EXECUTABLE               -45
#define CL_INVALID_KERNEL_NAME                      -46
#define CL_INVALID_KERNEL_DEFINITION                -47
#define CL_INVALID_KERNEL                           -48
#define CL_INVALID_ARG_INDEX                        -49
#define CL_INVALID_ARG_VALUE                        -50
#define CL_INVALID_ARG_SIZE                         -51
#define CL_INVALID_KERNEL_ARGS                      -52
#define CL_INVALID_WORK_DIMENSION                   -53
#define CL_INVALID_WORK_GROUP_SIZE                  -54
#define CL_INVALID_WORK_ITEM_SIZE                   -55
#define CL_INVALID_GLOBAL_OFFSET                    -56
#define CL_INVALID_EVENT_WAIT_LIST                  -57
#define CL_INVALID_EVENT                            -58
#define CL_INVALID_OPERATION                        -59
#define CL_INVALID_GL_OBJECT                        -60
#define CL_INVALID_BUFFER_SIZE                      -61
#define CL_INVALID_MIP_LEVEL                        -62
#define CL_INVALID_GLOBAL_WORK_SIZE                 -63
#define CL_INVALID_PROPERTY                         -64
#define CL_INVALID_IMAGE_DESCRIPTOR                 -65
#define CL_INVALID_COMPILER_OPTIONS                 -66
#define CL_INVALID_LINKER_OPTIONS                   -67
#define CL_INVALID_DEVICE_PARTITION_COUNT           -68
#define CL_INVALID_PIPE_SIZE                        -69
#define CL_INVALID_DEVICE_QUEUE                     -70
#define CL_INVALID_SPEC_ID                          -71
#define CL_MAX_SIZE_RESTRICTION_EXCEEDED            -72

/* cl_bool */
#define CL_FALSE                                    0
#define CL_TRUE                                     1
#define CL_BLOCKING                                 CL_TRUE
#define CL_NON_BLOCKING                             CL_FALSE

/* cl_platform_info */
#define CL_PLATFORM_PROFILE                         0x0900
#define CL_PLATFORM_VERSION                         0x0901
#define CL_PLATFORM_NAME                            0x0902
#define CL_PLATFORM_VENDOR                          0x0903
#define CL_PLATFORM_EXTENSIONS                      0x0904
#define CL_PLATFORM_HOST_TIMER_RESOLUTION           0x0905
#define CL_PLATFORM_NUMERIC_VERSION                 0x0906
#define CL_PLATFORM_EXTENSIONS_WITH_VERSION         0x0907

/* cl_device_type - bitfield */
#define CL_DEVICE_TYPE_DEFAULT                      (1 << 0)
#define CL_DEVICE_TYPE_CPU                          (1 << 1)
#define CL_DEVICE_TYPE_GPU                          (1 << 2)
#define CL_DEVICE_TYPE_ACCELERATOR                  (1 << 3)
#define CL_DEVICE_TYPE_CUSTOM                       (1 << 4)
#define CL_DEVICE_TYPE_ALL                          0xFFFFFFFF

/* cl_device_info */
#define CL_DEVICE_TYPE                              0x1000
#define CL_DEVICE_VENDOR_ID                         0x1001
#define CL_DEVICE_MAX_COMPUTE_UNITS                 0x1002
#define CL_DEVICE_MAX_WORK_ITEM_DIMENSIONS          0x1003
#define CL_DEVICE_MAX_WORK_GROUP_SIZE               0x1004
#define CL_DEVICE_MAX_WORK_ITEM_SIZES               0x1005
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_CHAR       0x1006
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_SHORT      0x1007
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_INT        0x1008
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_LONG       0x1009
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_FLOAT      0x100A
#define CL_DEVICE_PREFERRED_VECTOR_WIDTH_DOUBLE     0x100B
#define CL_DEVICE_MAX_CLOCK_FREQUENCY               0x100C
#define CL_DEVICE_ADDRESS_BITS                      0x100D
#define CL_DEVICE_MAX_READ_IMAGE_ARGS               0x100E
#define CL_DEVICE_MAX_WRITE_IMAGE_ARGS              0x100F
#define CL_DEVICE_MAX_MEM_ALLOC_SIZE                0x1010
#define CL_DEVICE_IMAGE2D_MAX_WIDTH                 0x1011
#define CL_DEVICE_IMAGE2D_MAX_HEIGHT                0x1012
#define CL_DEVICE_IMAGE3D_MAX_WIDTH                 0x1013
#define CL_DEVICE_IMAGE3D_MAX_HEIGHT                0x1014
#define CL_DEVICE_IMAGE3D_MAX_DEPTH                 0x1015
#define CL_DEVICE_IMAGE_SUPPORT                     0x1016
#define CL_DEVICE_MAX_PARAMETER_SIZE                0x1017
#define CL_DEVICE_MAX_SAMPLERS                      0x1018
#define CL_DEVICE_MEM_BASE_ADDR_ALIGN               0x1019
#define CL_DEVICE_MIN_DATA_TYPE_ALIGN_SIZE          0x101A
#define CL_DEVICE_SINGLE_FP_CONFIG                  0x101B
#define CL_DEVICE_GLOBAL_MEM_CACHE_TYPE             0x101C
#define CL_DEVICE_GLOBAL_MEM_CACHELINE_SIZE         0x101D
#define CL_DEVICE_GLOBAL_MEM_CACHE_SIZE             0x101E
#define CL_DEVICE_GLOBAL_MEM_SIZE                   0x101F
#define CL_DEVICE_MAX_CONSTANT_BUFFER_SIZE          0x1020
#define CL_DEVICE_MAX_CONSTANT_ARGS                 0x1021
#define CL_DEVICE_LOCAL_MEM_TYPE                    0x1022
#define CL_DEVICE_LOCAL_MEM_SIZE                    0x1023
#define CL_DEVICE_ERROR_CORRECTION_SUPPORT          0x1024
#define CL_DEVICE_PROFILING_TIMER_RESOLUTION        0x1025
#define CL_DEVICE_ENDIAN_LITTLE                     0x1026
#define CL_DEVICE_AVAILABLE                         0x1027
#define CL_DEVICE_COMPILER_AVAILABLE                0x1028
#define CL_DEVICE_EXECUTION_CAPABILITIES            0x1029
#define CL_DEVICE_QUEUE_PROPERTIES                  0x102A    /* deprecated */
#define CL_DEVICE_QUEUE_ON_HOST_PROPERTIES          0x102A
#define CL_DEVICE_NAME                              0x102B
#define CL_DEVICE_VENDOR                            0x102C
#define CL_DRIVER_VERSION                           0x102D
#define CL_DEVICE_PROFILE                           0x102E
#define CL_DEVICE_VERSION                           0x102F
#define CL_DEVICE_EXTENSIONS                        0x1030
#define CL_DEVICE_PLATFORM                          0x1031
#define CL_DEVICE_DOUBLE_FP_CONFIG                  0x1032
#define CL_DEVICE_OPENCL_C_VERSION                  0x103D
#define CL_DEVICE_LINKER_AVAILABLE                  0x103E
#define CL_DEVICE_BUILT_IN_KERNELS                  0x103F
#define CL_DEVICE_IMAGE_MAX_BUFFER_SIZE             0x1040
#define CL_DEVICE_IMAGE_MAX_ARRAY_SIZE              0x1041
#define CL_DEVICE_PARENT_DEVICE                     0x1042
#define CL_DEVICE_PARTITION_MAX_SUB_DEVICES         0x1043
#define CL_DEVICE_PARTITION_PROPERTIES              0x1044
#define CL_DEVICE_PARTITION_AFFINITY_DOMAIN         0x1045
#define CL_DEVICE_PARTITION_TYPE                    0x1046
#define CL_DEVICE_REFERENCE_COUNT                   0x1047
#define CL_DEVICE_PREFERRED_INTEROP_USER_SYNC       0x1048
#define CL_DEVICE_PRINTF_BUFFER_SIZE                0x1049
#define CL_DEVICE_IMAGE_PITCH_ALIGNMENT             0x104A
#define CL_DEVICE_IMAGE_BASE_ADDRESS_ALIGNMENT      0x104B
#define CL_DEVICE_MAX_READ_WRITE_IMAGE_ARGS         0x104C
#define CL_DEVICE_MAX_GLOBAL_VARIABLE_SIZE          0x104D
#define CL_DEVICE_QUEUE_ON_DEVICE_PROPERTIES        0x104E
#define CL_DEVICE_QUEUE_ON_DEVICE_PREFERRED_SIZE    0x104F
#define CL_DEVICE_QUEUE_ON_DEVICE_MAX_SIZE          0x1050
#define CL_DEVICE_MAX_ON_DEVICE_QUEUES              0x1051
#define CL_DEVICE_MAX_ON_DEVICE_EVENTS              0x1052
#define CL_DEVICE_SVM_CAPABILITIES                  0x1053
#define CL_DEVICE_GLOBAL_VARIABLE_PREFERRED_TOTAL_SIZE 0x1054
#define CL_DEVICE_MAX_PIPE_ARGS                     0x1055
#define CL_DEVICE_PIPE_MAX_ACTIVE_RESERVATIONS      0x1056
#define CL_DEVICE_PIPE_MAX_PACKET_SIZE              0x1057
#define CL_DEVICE_PREFERRED_PLATFORM_ATOMIC_ALIGNMENT 0x1058
#define CL_DEVICE_PREFERRED_GLOBAL_ATOMIC_ALIGNMENT 0x1059
#define CL_DEVICE_PREFERRED_LOCAL_ATOMIC_ALIGNMENT  0x105A
#define CL_DEVICE_IL_VERSION                        0x105B
#define CL_DEVICE_MAX_NUM_SUB_GROUPS                0x105C
#define CL_DEVICE_SUB_GROUP_INDEPENDENT_FORWARD_PROGRESS 0x105D
#define CL_DEVICE_NUMERIC_VERSION                   0x105E
#define CL_DEVICE_EXTENSIONS_WITH_VERSION           0x1060
#define CL_DEVICE_ILS_WITH_VERSION                  0x1061
#define CL_DEVICE_BUILT_IN_KERNELS_WITH_VERSION     0x1062
#define CL_DEVICE_ATOMIC_MEMORY_CAPABILITIES        0x1063
#define CL_DEVICE_ATOMIC_FENCE_CAPABILITIES         0x1064
#define CL_DEVICE_NON_UNIFORM_WORK_GROUP_SUPPORT    0x1065
#define CL_DEVICE_OPENCL_C_ALL_VERSIONS             0x1066
#define CL_DEVICE_PREFERRED_WORK_GROUP_SIZE_MULTIPLE 0x1067
#define CL_DEVICE_WORK_GROUP_COLLECTIVE_FUNCTIONS_SUPPORT 0x1068
#define CL_DEVICE_GENERIC_ADDRESS_SPACE_SUPPORT     0x1069
#define CL_DEVICE_OPENCL_C_FEATURES                 0x106F
#define CL_DEVICE_DEVICE_ENQUEUE_CAPABILITIES       0x1070
#define CL_DEVICE_PIPE_SUPPORT                      0x1071
#define CL_DEVICE_LATEST_CONFORMANCE_VERSION_PASSED 0x1072

/* cl_mem_flags - bitfield */
#define CL_MEM_READ_WRITE                           (1 << 0)
#define CL_MEM_WRITE_ONLY                           (1 << 1)
#define CL_MEM_READ_ONLY                            (1 << 2)
#define CL_MEM_USE_HOST_PTR                         (1 << 3)
#define CL_MEM_ALLOC_HOST_PTR                       (1 << 4)
#define CL_MEM_COPY_HOST_PTR                        (1 << 5)
#define CL_MEM_HOST_WRITE_ONLY                      (1 << 7)
#define CL_MEM_HOST_READ_ONLY                       (1 << 8)
#define CL_MEM_HOST_NO_ACCESS                       (1 << 9)
#define CL_MEM_SVM_FINE_GRAIN_BUFFER                (1 << 10)  /* used by cl_svm_mem_flags only */
#define CL_MEM_SVM_ATOMICS                          (1 << 11)  /* used by cl_svm_mem_flags only */
#define CL_MEM_KERNEL_READ_AND_WRITE                (1 << 12)

/* cl_program_build_info */
#define CL_PROGRAM_BUILD_STATUS                     0x1181
#define CL_PROGRAM_BUILD_OPTIONS                    0x1182
#define CL_PROGRAM_BUILD_LOG                        0x1183
#define CL_PROGRAM_BINARY_TYPE                      0x1184
#define CL_PROGRAM_BUILD_GLOBAL_VARIABLE_TOTAL_SIZE 0x1185

/* cl_build_status */
#define CL_BUILD_SUCCESS                            0
#define CL_BUILD_NONE                               -1
#define CL_BUILD_ERROR                              -2
#define CL_BUILD_IN_PROGRESS                        -3

/* cl_command_queue_properties - bitfield */
#define CL_QUEUE_OUT_OF_ORDER_EXEC_MODE_ENABLE      (1 << 0)
#define CL_QUEUE_PROFILING_ENABLE                   (1 << 1)
#define CL_QUEUE_ON_DEVICE                          (1 << 2)
#define CL_QUEUE_ON_DEVICE_DEFAULT                  (1 << 3)

/* Marker macros for API visibility */
#ifndef CL_API_ENTRY
#define CL_API_ENTRY
#endif
#ifndef CL_API_CALL
#if defined(_WIN32)
#define CL_API_CALL     __stdcall
#else
#define CL_API_CALL
#endif
#endif
#ifndef CL_CALLBACK
#if defined(_WIN32)
#define CL_CALLBACK     __stdcall
#else
#define CL_CALLBACK
#endif
#endif
#ifndef CL_API_SUFFIX__VERSION_1_0
#define CL_API_SUFFIX__VERSION_1_0
#endif
#ifndef CL_API_SUFFIX__VERSION_1_1
#define CL_API_SUFFIX__VERSION_1_1
#endif
#ifndef CL_API_SUFFIX__VERSION_1_2
#define CL_API_SUFFIX__VERSION_1_2
#endif
#ifndef CL_API_SUFFIX__VERSION_2_0
#define CL_API_SUFFIX__VERSION_2_0
#endif
#ifndef CL_API_SUFFIX__VERSION_2_1
#define CL_API_SUFFIX__VERSION_2_1
#endif
#ifndef CL_API_SUFFIX__VERSION_2_2
#define CL_API_SUFFIX__VERSION_2_2
#endif
#ifndef CL_API_SUFFIX__VERSION_3_0
#define CL_API_SUFFIX__VERSION_3_0
#endif
#ifndef CL_EXT_SUFFIX__VERSION_1_0_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_1_0_DEPRECATED
#endif
#ifndef CL_EXT_PREFIX__VERSION_1_1_DEPRECATED
#define CL_EXT_PREFIX__VERSION_1_1_DEPRECATED
#endif
#ifndef CL_EXT_SUFFIX__VERSION_1_1_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_1_1_DEPRECATED
#endif
#ifndef CL_EXT_SUFFIX__VERSION_1_2_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_1_2_DEPRECATED
#endif
#ifndef CL_EXT_SUFFIX__VERSION_2_0_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_2_0_DEPRECATED
#endif
#ifndef CL_EXT_SUFFIX__VERSION_2_1_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_2_1_DEPRECATED
#endif
#ifndef CL_EXT_SUFFIX__VERSION_2_2_DEPRECATED
#define CL_EXT_SUFFIX__VERSION_2_2_DEPRECATED
#endif

#ifdef __cplusplus
}
#endif

#endif /* __CL_PLATFORM_H */
