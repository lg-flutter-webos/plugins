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
 * Bundled for opencl_webos: webOS NDK sysroot has no OpenCL headers.
 *
 * Only the entry points used by the plugin are declared here.
 * This keeps the file compact and avoids importing image/pipe/SVM APIs
 * that are not present on all ICD versions. */

#ifndef __OPENCL_CL_H
#define __OPENCL_CL_H

#include <CL/cl_platform.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ── Opaque handles ──────────────────────────────────────────────────────── */

typedef struct _cl_platform_id *    cl_platform_id;
typedef struct _cl_device_id *      cl_device_id;
typedef struct _cl_context *        cl_context;
typedef struct _cl_command_queue *  cl_command_queue;
typedef struct _cl_mem *            cl_mem;
typedef struct _cl_program *        cl_program;
typedef struct _cl_kernel *         cl_kernel;
typedef struct _cl_event *          cl_event;
typedef struct _cl_sampler *        cl_sampler;

/* ── Platform API ────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_int CL_API_CALL
clGetPlatformIDs(
    cl_uint          num_entries,
    cl_platform_id * platforms,
    cl_uint *        num_platforms) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clGetPlatformInfo(
    cl_platform_id   platform,
    cl_platform_info param_name,
    size_t           param_value_size,
    void *           param_value,
    size_t *         param_value_size_ret) CL_API_SUFFIX__VERSION_1_0;

/* ── Device API ──────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_int CL_API_CALL
clGetDeviceIDs(
    cl_platform_id   platform,
    cl_device_type   device_type,
    cl_uint          num_entries,
    cl_device_id *   devices,
    cl_uint *        num_devices) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clGetDeviceInfo(
    cl_device_id    device,
    cl_device_info  param_name,
    size_t          param_value_size,
    void *          param_value,
    size_t *        param_value_size_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseDevice(
    cl_device_id device) CL_API_SUFFIX__VERSION_1_2;

/* ── Context API ─────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_context CL_API_CALL
clCreateContext(
    const cl_context_properties * properties,
    cl_uint                num_devices,
    const cl_device_id *   devices,
    void (CL_CALLBACK * pfn_notify)(const char * errinfo,
                                    const void * private_info,
                                    size_t       cb,
                                    void *       user_data),
    void *                 user_data,
    cl_int *               errcode_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseContext(
    cl_context context) CL_API_SUFFIX__VERSION_1_0;

/* ── Command queue API ───────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_command_queue CL_API_CALL
clCreateCommandQueue(
    cl_context                  context,
    cl_device_id                device,
    cl_command_queue_properties properties,
    cl_int *                    errcode_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseCommandQueue(
    cl_command_queue command_queue) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clFinish(
    cl_command_queue command_queue) CL_API_SUFFIX__VERSION_1_0;

/* ── Memory object API ───────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_mem CL_API_CALL
clCreateBuffer(
    cl_context   context,
    cl_mem_flags flags,
    size_t       size,
    void *       host_ptr,
    cl_int *     errcode_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseMemObject(
    cl_mem memobj) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clEnqueueReadBuffer(
    cl_command_queue  command_queue,
    cl_mem            buffer,
    cl_bool           blocking_read,
    size_t            offset,
    size_t            size,
    void *            ptr,
    cl_uint           num_events_in_wait_list,
    const cl_event *  event_wait_list,
    cl_event *        event) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clEnqueueWriteBuffer(
    cl_command_queue  command_queue,
    cl_mem            buffer,
    cl_bool           blocking_write,
    size_t            offset,
    size_t            size,
    const void *      ptr,
    cl_uint           num_events_in_wait_list,
    const cl_event *  event_wait_list,
    cl_event *        event) CL_API_SUFFIX__VERSION_1_0;

/* ── Program API ─────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_program CL_API_CALL
clCreateProgramWithSource(
    cl_context        context,
    cl_uint           count,
    const char **     strings,
    const size_t *    lengths,
    cl_int *          errcode_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clBuildProgram(
    cl_program           program,
    cl_uint              num_devices,
    const cl_device_id * device_list,
    const char *         options,
    void (CL_CALLBACK *  pfn_notify)(cl_program program,
                                     void *     user_data),
    void *               user_data) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clGetProgramBuildInfo(
    cl_program             program,
    cl_device_id           device,
    cl_program_build_info  param_name,
    size_t                 param_value_size,
    void *                 param_value,
    size_t *               param_value_size_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseProgram(
    cl_program program) CL_API_SUFFIX__VERSION_1_0;

/* ── Kernel API ──────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_kernel CL_API_CALL
clCreateKernel(
    cl_program   program,
    const char * kernel_name,
    cl_int *     errcode_ret) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clSetKernelArg(
    cl_kernel   kernel,
    cl_uint     arg_index,
    size_t      arg_size,
    const void * arg_value) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clEnqueueNDRangeKernel(
    cl_command_queue command_queue,
    cl_kernel        kernel,
    cl_uint          work_dim,
    const size_t *   global_work_offset,
    const size_t *   global_work_size,
    const size_t *   local_work_size,
    cl_uint          num_events_in_wait_list,
    const cl_event * event_wait_list,
    cl_event *       event) CL_API_SUFFIX__VERSION_1_0;

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseKernel(
    cl_kernel kernel) CL_API_SUFFIX__VERSION_1_0;

/* ── Event API ───────────────────────────────────────────────────────────── */

extern CL_API_ENTRY cl_int CL_API_CALL
clReleaseEvent(
    cl_event event) CL_API_SUFFIX__VERSION_1_0;

#ifdef __cplusplus
}
#endif

#endif /* __OPENCL_CL_H */
