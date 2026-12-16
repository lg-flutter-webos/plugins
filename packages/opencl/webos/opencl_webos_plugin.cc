// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// opencl_webos MethodChannel implementation.
// OpenCL is loaded at runtime via dlopen; see LoadOpenCL() below.
#include "include/opencl_webos/opencl_webos_plugin.h"
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>
#include <flutter_webos.h>
#define CL_TARGET_OPENCL_VERSION 300
#include <CL/cl.h>
#include <dlfcn.h>
#include <cstdint>
#include <memory>
#include <mutex>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>
#include <sys/utsname.h>
// ── OpenCL dispatch table ─────────────────────────────────────────────────────
// One function pointer per OpenCL entry point used by this plugin.
// Populated once by LoadOpenCL(); called via the CL() macro.
struct OpenCLDispatch {
    // Platform
    cl_int           (*clGetPlatformIDs)(cl_uint, cl_platform_id*, cl_uint*);
    cl_int           (*clGetPlatformInfo)(cl_platform_id, cl_platform_info,
                                          size_t, void*, size_t*);
    // Device
    cl_int           (*clGetDeviceIDs)(cl_platform_id, cl_device_type, cl_uint,
                                       cl_device_id*, cl_uint*);
    cl_int           (*clGetDeviceInfo)(cl_device_id, cl_device_info,
                                        size_t, void*, size_t*);
    // Context
    cl_context       (*clCreateContext)(const cl_context_properties*, cl_uint,
                                        const cl_device_id*,
                                        void(*)(const char*, const void*,
                                                size_t, void*),
                                        void*, cl_int*);
    cl_int           (*clReleaseContext)(cl_context);
    // Command queue
    cl_command_queue (*clCreateCommandQueue)(cl_context, cl_device_id,
                                             cl_command_queue_properties,
                                             cl_int*);
    cl_int           (*clReleaseCommandQueue)(cl_command_queue);
    cl_int           (*clFinish)(cl_command_queue);
    // Memory
    cl_mem           (*clCreateBuffer)(cl_context, cl_mem_flags, size_t,
                                       void*, cl_int*);
    cl_int           (*clReleaseMemObject)(cl_mem);
    cl_int           (*clEnqueueWriteBuffer)(cl_command_queue, cl_mem, cl_bool,
                                             size_t, size_t, const void*,
                                             cl_uint, const cl_event*,
                                             cl_event*);
    cl_int           (*clEnqueueReadBuffer)(cl_command_queue, cl_mem, cl_bool,
                                            size_t, size_t, void*,
                                            cl_uint, const cl_event*,
                                            cl_event*);
    // Program
    cl_program       (*clCreateProgramWithSource)(cl_context, cl_uint,
                                                  const char**, const size_t*,
                                                  cl_int*);
    cl_int           (*clBuildProgram)(cl_program, cl_uint, const cl_device_id*,
                                       const char*,
                                       void(*)(cl_program, void*), void*);
    cl_int           (*clGetProgramBuildInfo)(cl_program, cl_device_id,
                                              cl_program_build_info,
                                              size_t, void*, size_t*);
    cl_int           (*clReleaseProgram)(cl_program);
    // Kernel
    cl_kernel        (*clCreateKernel)(cl_program, const char*, cl_int*);
    cl_int           (*clSetKernelArg)(cl_kernel, cl_uint, size_t, const void*);
    cl_int           (*clEnqueueNDRangeKernel)(cl_command_queue, cl_kernel,
                                               cl_uint,
                                               const size_t*, const size_t*,
                                               const size_t*, cl_uint,
                                               const cl_event*, cl_event*);
    cl_int           (*clReleaseKernel)(cl_kernel);
};
static OpenCLDispatch g_cl            = {};
static void*          g_dlhandle      = nullptr;
static bool           g_cl_loaded     = false;
static bool           g_load_attempted = false;  // prevents repeated dlopen on failure
// Calls g_cl.fn(...) — e.g. CL(clGetPlatformIDs)(0, nullptr, &num).
#define CL(fn) g_cl.fn
// Resolves one symbol via dlsym; closes handle and returns false if missing.
static bool Resolve(void* handle, void** out, const char* name) {
    *out = dlsym(handle, name);
    return (*out != nullptr);
}
// ── LoadOpenCL ────────────────────────────────────────────────────────────────
// Loads the Mali OpenCL runtime directly (bypassing the ICD loader which reads
// /etc/OpenCL/vendors/ — not mounted in the jailer sandbox) and resolves all
// required symbols. Returns false on failure or repeated calls after failure.
static bool LoadOpenCL() {
    if (g_cl_loaded)      return true;
    if (g_load_attempted) return false;
    g_load_attempted = true;
    // ── Load OpenCL runtime ───────────────────────────────────────────────────
    // Try libmali.so directly first — bypasses the ICD loader which reads
    // /etc/OpenCL/vendors/mali.icd (not mounted in the jailer sandbox).
    void* h = dlopen("libmali.so", RTLD_LAZY | RTLD_GLOBAL);
    if (!h) h = dlopen("libOpenCL.so.1", RTLD_LAZY | RTLD_GLOBAL);
    if (!h) h = dlopen("libOpenCL.so",   RTLD_LAZY | RTLD_GLOBAL);
    if (!h) return false;
#define LOAD(fn) \
    if (!Resolve(h, reinterpret_cast<void**>(&g_cl.fn), #fn)) { \
        dlclose(h); return false; \
    }
    LOAD(clGetPlatformIDs)
    LOAD(clGetPlatformInfo)
    LOAD(clGetDeviceIDs)
    LOAD(clGetDeviceInfo)
    LOAD(clCreateContext)
    LOAD(clReleaseContext)
    LOAD(clCreateCommandQueue)
    LOAD(clReleaseCommandQueue)
    LOAD(clFinish)
    LOAD(clCreateBuffer)
    LOAD(clReleaseMemObject)
    LOAD(clEnqueueWriteBuffer)
    LOAD(clEnqueueReadBuffer)
    LOAD(clCreateProgramWithSource)
    LOAD(clBuildProgram)
    LOAD(clGetProgramBuildInfo)
    LOAD(clReleaseProgram)
    LOAD(clCreateKernel)
    LOAD(clSetKernelArg)
    LOAD(clEnqueueNDRangeKernel)
    LOAD(clReleaseKernel)
#undef LOAD
    g_dlhandle  = h;
    g_cl_loaded = true;
    return true;
}
// ── Error string helper ───────────────────────────────────────────────────────
static std::string ClErrorString(cl_int err) {
    switch (err) {
        case CL_SUCCESS:                         return "CL_SUCCESS";
        case CL_DEVICE_NOT_FOUND:                return "CL_DEVICE_NOT_FOUND";
        case CL_DEVICE_NOT_AVAILABLE:            return "CL_DEVICE_NOT_AVAILABLE";
        case CL_COMPILER_NOT_AVAILABLE:          return "CL_COMPILER_NOT_AVAILABLE";
        case CL_MEM_OBJECT_ALLOCATION_FAILURE:   return "CL_MEM_OBJECT_ALLOCATION_FAILURE";
        case CL_OUT_OF_RESOURCES:                return "CL_OUT_OF_RESOURCES";
        case CL_OUT_OF_HOST_MEMORY:              return "CL_OUT_OF_HOST_MEMORY";
        case CL_BUILD_PROGRAM_FAILURE:           return "CL_BUILD_PROGRAM_FAILURE";
        case CL_INVALID_VALUE:                   return "CL_INVALID_VALUE";
        case CL_INVALID_DEVICE_TYPE:             return "CL_INVALID_DEVICE_TYPE";
        case CL_INVALID_PLATFORM:                return "CL_INVALID_PLATFORM";
        case CL_INVALID_DEVICE:                  return "CL_INVALID_DEVICE";
        case CL_INVALID_CONTEXT:                 return "CL_INVALID_CONTEXT";
        case CL_INVALID_COMMAND_QUEUE:           return "CL_INVALID_COMMAND_QUEUE";
        case CL_INVALID_HOST_PTR:                return "CL_INVALID_HOST_PTR";
        case CL_INVALID_MEM_OBJECT:              return "CL_INVALID_MEM_OBJECT";
        case CL_INVALID_BINARY:                  return "CL_INVALID_BINARY";
        case CL_INVALID_BUILD_OPTIONS:           return "CL_INVALID_BUILD_OPTIONS";
        case CL_INVALID_PROGRAM:                 return "CL_INVALID_PROGRAM";
        case CL_INVALID_PROGRAM_EXECUTABLE:      return "CL_INVALID_PROGRAM_EXECUTABLE";
        case CL_INVALID_KERNEL_NAME:             return "CL_INVALID_KERNEL_NAME";
        case CL_INVALID_KERNEL:                  return "CL_INVALID_KERNEL";
        case CL_INVALID_ARG_INDEX:               return "CL_INVALID_ARG_INDEX";
        case CL_INVALID_ARG_VALUE:               return "CL_INVALID_ARG_VALUE";
        case CL_INVALID_ARG_SIZE:                return "CL_INVALID_ARG_SIZE";
        case CL_INVALID_KERNEL_ARGS:             return "CL_INVALID_KERNEL_ARGS";
        case CL_INVALID_WORK_DIMENSION:          return "CL_INVALID_WORK_DIMENSION";
        case CL_INVALID_WORK_GROUP_SIZE:         return "CL_INVALID_WORK_GROUP_SIZE";
        case CL_INVALID_WORK_ITEM_SIZE:          return "CL_INVALID_WORK_ITEM_SIZE";
        case CL_INVALID_GLOBAL_WORK_SIZE:        return "CL_INVALID_GLOBAL_WORK_SIZE";
        case CL_INVALID_BUFFER_SIZE:             return "CL_INVALID_BUFFER_SIZE";
        default: {
            std::ostringstream os;
            os << "CL_ERROR(" << err << ")";
            return os.str();
        }
    }
}
// ── OpenCL string queries ─────────────────────────────────────────────────────
static std::string GetDeviceString(cl_device_id device, cl_device_info param) {
    size_t size = 0;
    if (CL(clGetDeviceInfo)(device, param, 0, nullptr, &size) != CL_SUCCESS
            || size == 0)
        return "";
    std::string s(size, '\0');
    CL(clGetDeviceInfo)(device, param, size, &s[0], nullptr);
    if (!s.empty() && s.back() == '\0') s.pop_back();
    return s;
}
static std::string GetPlatformString(cl_platform_id platform,
                                      cl_platform_info param) {
    size_t size = 0;
    if (CL(clGetPlatformInfo)(platform, param, 0, nullptr, &size) != CL_SUCCESS
            || size == 0)
        return "";
    std::string s(size, '\0');
    CL(clGetPlatformInfo)(platform, param, size, &s[0], nullptr);
    if (!s.empty() && s.back() == '\0') s.pop_back();
    return s;
}
static std::string DeviceTypeName(cl_device_type t) {
    if (t & CL_DEVICE_TYPE_GPU)         return "GPU";
    if (t & CL_DEVICE_TYPE_CPU)         return "CPU";
    if (t & CL_DEVICE_TYPE_ACCELERATOR) return "ACCELERATOR";
    if (t & CL_DEVICE_TYPE_CUSTOM)      return "CUSTOM";
    return "DEFAULT";
}
// ── Handle store ──────────────────────────────────────────────────────────────
// Maps opaque int64 IDs to CL object pointers owned by this plugin.
// Dart holds only the ID; the plugin resolves it on each call.
template<typename T>
class HandleStore {
public:
    int64_t Insert(T obj) {
        std::lock_guard<std::mutex> lock(mu_);
        int64_t id = ++next_id_;
        store_[id] = obj;
        return id;
    }
    // Returns nullptr (T{}) when the id is not found.
    T Get(int64_t id) const {
        std::lock_guard<std::mutex> lock(mu_);
        auto it = store_.find(id);
        return (it != store_.end()) ? it->second : nullptr;
    }
    bool Remove(int64_t id, T* out = nullptr) {
        std::lock_guard<std::mutex> lock(mu_);
        auto it = store_.find(id);
        if (it == store_.end()) return false;
        if (out) *out = it->second;
        store_.erase(it);
        return true;
    }
    void Clear() {
        std::lock_guard<std::mutex> lock(mu_);
        store_.clear();
    }
private:
    mutable std::mutex mu_;
    int64_t next_id_ = 0;
    std::unordered_map<int64_t, T> store_;
};
// Bundles cl_context and cl_command_queue under a single handle.
struct ContextRecord {
    cl_context       context  = nullptr;
    cl_device_id     device   = nullptr;
    cl_command_queue queue    = nullptr;
};
static HandleStore<cl_platform_id>   g_platforms;
static HandleStore<cl_device_id>     g_devices;
static HandleStore<ContextRecord*>   g_contexts;
static HandleStore<cl_program>       g_programs;
static HandleStore<cl_kernel>        g_kernels;
static HandleStore<cl_mem>           g_buffers;
// ── Argument helpers ──────────────────────────────────────────────────────────
static const std::string* GetStr(const flutter::EncodableMap& m,
                                  const std::string& key) {
    auto it = m.find(flutter::EncodableValue(key));
    return (it != m.end()) ? std::get_if<std::string>(&it->second) : nullptr;
}
static const flutter::EncodableList* GetList(const flutter::EncodableMap& m,
                                              const std::string& key) {
    auto it = m.find(flutter::EncodableValue(key));
    return (it != m.end()) ? std::get_if<flutter::EncodableList>(&it->second)
                           : nullptr;
}
// Reads an integer argument that may arrive as int32 or int64 (ARM 32-bit).
static int64_t GetInt(const flutter::EncodableMap& m, const std::string& key) {
    auto it = m.find(flutter::EncodableValue(key));
    if (it == m.end()) return -1;
    if (auto* v = std::get_if<int64_t>(&it->second)) return *v;
    if (auto* v = std::get_if<int32_t>(&it->second)) return static_cast<int64_t>(*v);
    return -1;
}
// ── Plugin class ──────────────────────────────────────────────────────────────
class OpenclWebosPlugin : public flutter::Plugin {
public:
    static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);
    OpenclWebosPlugin() = default;
    ~OpenclWebosPlugin() override = default;
private:
    void HandleMethodCall(
        const flutter::MethodCall<flutter::EncodableValue>& call,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
    void OnGetPlatforms(
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnGetDevices(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnCreateContext(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnReleaseContext(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnBuildProgram(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnReleaseProgram(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnCreateKernel(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnExecuteKernel(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnReleaseKernel(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnCreateBuffer(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnWriteBuffer(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnReadBuffer(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    void OnReleaseBuffer(
        const flutter::EncodableMap& args,
        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r);
    std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};
// ── Registration ──────────────────────────────────────────────────────────────
void OpenclWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar)
{
    auto channel =
        std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
            registrar->messenger(),
            "opencl_webos",
            &flutter::StandardMethodCodec::GetInstance());
    auto plugin = std::make_unique<OpenclWebosPlugin>();
    channel->SetMethodCallHandler(
        [p = plugin.get()](const auto& call, auto result) {
            p->HandleMethodCall(call, std::move(result));
        });
    plugin->channel_ = std::move(channel);
    registrar->AddPlugin(std::move(plugin));
}
// ── Method dispatch ───────────────────────────────────────────────────────────
void OpenclWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result)
{
    const std::string& method = call.method_name();
    // getPlatformVersion is a channel connectivity check; no OpenCL needed.
    if (method == "getPlatformVersion") {
        struct utsname u = {};
        uname(&u);
        result->Success(flutter::EncodableValue(std::string("Linux ") + u.version));
        return;
    }
    // All other methods require the TV OpenCL runtime.
    if (!LoadOpenCL()) {
        result->Error("OPENCL_UNAVAILABLE",
                      "libOpenCL.so.1 not found. "
                      "OpenCL requires /usr/lib/libOpenCL.so.1 on the TV.");
        return;
    }
    if (method == "getPlatforms") {
        OnGetPlatforms(std::move(result));
        return;
    }
    const auto* args_ptr = std::get_if<flutter::EncodableMap>(call.arguments());
    if (!args_ptr) {
        result->Error("INVALID_ARG", "Expected map arguments for " + method);
        return;
    }
    const auto& args = *args_ptr;
    if      (method == "getDevices")     OnGetDevices(args, std::move(result));
    else if (method == "createContext")  OnCreateContext(args, std::move(result));
    else if (method == "releaseContext") OnReleaseContext(args, std::move(result));
    else if (method == "buildProgram")   OnBuildProgram(args, std::move(result));
    else if (method == "releaseProgram") OnReleaseProgram(args, std::move(result));
    else if (method == "createKernel")   OnCreateKernel(args, std::move(result));
    else if (method == "executeKernel")  OnExecuteKernel(args, std::move(result));
    else if (method == "releaseKernel")  OnReleaseKernel(args, std::move(result));
    else if (method == "createBuffer")   OnCreateBuffer(args, std::move(result));
    else if (method == "writeBuffer")    OnWriteBuffer(args, std::move(result));
    else if (method == "readBuffer")     OnReadBuffer(args, std::move(result));
    else if (method == "releaseBuffer")  OnReleaseBuffer(args, std::move(result));
    else                                 result->NotImplemented();
}
// ── Platform discovery ────────────────────────────────────────────────────────
void OpenclWebosPlugin::OnGetPlatforms(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    cl_uint num = 0;
    cl_int  err = CL(clGetPlatformIDs)(0, nullptr, &num);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clGetPlatformIDs: " + ClErrorString(err));
        return;
    }
    if (num == 0) {
        r->Success(flutter::EncodableValue(flutter::EncodableList{}));
        return;
    }
    std::vector<cl_platform_id> platforms(num);
    err = CL(clGetPlatformIDs)(num, platforms.data(), nullptr);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clGetPlatformIDs(fill): " + ClErrorString(err));
        return;
    }
    // Refresh the platform store on each call; IDs are stable within a session.
    g_platforms.Clear();
    flutter::EncodableList out;
    for (cl_uint i = 0; i < num; ++i) {
        cl_platform_id pid = platforms[i];
        int64_t handle = g_platforms.Insert(pid);
        flutter::EncodableMap m;
        m[flutter::EncodableValue("platformId")] =
            flutter::EncodableValue(handle);
        m[flutter::EncodableValue("name")] =
            flutter::EncodableValue(GetPlatformString(pid, CL_PLATFORM_NAME));
        m[flutter::EncodableValue("vendor")] =
            flutter::EncodableValue(GetPlatformString(pid, CL_PLATFORM_VENDOR));
        m[flutter::EncodableValue("version")] =
            flutter::EncodableValue(GetPlatformString(pid, CL_PLATFORM_VERSION));
        m[flutter::EncodableValue("profile")] =
            flutter::EncodableValue(GetPlatformString(pid, CL_PLATFORM_PROFILE));
        out.push_back(flutter::EncodableValue(std::move(m)));
    }
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnGetDevices(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t platform_handle = GetInt(args, "platformId");
    cl_platform_id platform = g_platforms.Get(platform_handle);
    if (!platform) {
        r->Error("INVALID_ARG", "platformId not found");
        return;
    }
    cl_device_type dtype = CL_DEVICE_TYPE_ALL;
    const std::string* dt_str = GetStr(args, "deviceType");
    if (dt_str) {
        if      (*dt_str == "GPU")         dtype = CL_DEVICE_TYPE_GPU;
        else if (*dt_str == "CPU")         dtype = CL_DEVICE_TYPE_CPU;
        else if (*dt_str == "ACCELERATOR") dtype = CL_DEVICE_TYPE_ACCELERATOR;
        else if (*dt_str == "DEFAULT")     dtype = CL_DEVICE_TYPE_DEFAULT;
    }
    cl_uint num = 0;
    cl_int  err = CL(clGetDeviceIDs)(platform, dtype, 0, nullptr, &num);
    if (err == CL_DEVICE_NOT_FOUND || num == 0) {
        r->Success(flutter::EncodableValue(flutter::EncodableList{}));
        return;
    }
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clGetDeviceIDs: " + ClErrorString(err));
        return;
    }
    std::vector<cl_device_id> devices(num);
    err = CL(clGetDeviceIDs)(platform, dtype, num, devices.data(), nullptr);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clGetDeviceIDs(fill): " + ClErrorString(err));
        return;
    }
    flutter::EncodableList out;
    for (cl_uint i = 0; i < num; ++i) {
        cl_device_id dev = devices[i];
        int64_t handle = g_devices.Insert(dev);
        cl_device_type actual_type = 0;
        cl_uint  compute_units = 0;
        size_t   max_wg        = 0;
        cl_ulong global_mem    = 0;
        cl_ulong local_mem     = 0;
        cl_uint  clock_mhz     = 0;
        CL(clGetDeviceInfo)(dev, CL_DEVICE_TYPE,
            sizeof(actual_type), &actual_type, nullptr);
        CL(clGetDeviceInfo)(dev, CL_DEVICE_MAX_COMPUTE_UNITS,
            sizeof(compute_units), &compute_units, nullptr);
        CL(clGetDeviceInfo)(dev, CL_DEVICE_MAX_WORK_GROUP_SIZE,
            sizeof(max_wg), &max_wg, nullptr);
        CL(clGetDeviceInfo)(dev, CL_DEVICE_GLOBAL_MEM_SIZE,
            sizeof(global_mem), &global_mem, nullptr);
        CL(clGetDeviceInfo)(dev, CL_DEVICE_LOCAL_MEM_SIZE,
            sizeof(local_mem), &local_mem, nullptr);
        CL(clGetDeviceInfo)(dev, CL_DEVICE_MAX_CLOCK_FREQUENCY,
            sizeof(clock_mhz), &clock_mhz, nullptr);
        flutter::EncodableMap m;
        m[flutter::EncodableValue("deviceId")] =
            flutter::EncodableValue(handle);
        m[flutter::EncodableValue("name")] =
            flutter::EncodableValue(GetDeviceString(dev, CL_DEVICE_NAME));
        m[flutter::EncodableValue("vendor")] =
            flutter::EncodableValue(GetDeviceString(dev, CL_DEVICE_VENDOR));
        m[flutter::EncodableValue("version")] =
            flutter::EncodableValue(GetDeviceString(dev, CL_DEVICE_VERSION));
        m[flutter::EncodableValue("driverVersion")] =
            flutter::EncodableValue(GetDeviceString(dev, CL_DRIVER_VERSION));
        m[flutter::EncodableValue("deviceType")] =
            flutter::EncodableValue(DeviceTypeName(actual_type));
        m[flutter::EncodableValue("computeUnits")] =
            flutter::EncodableValue(static_cast<int32_t>(compute_units));
        m[flutter::EncodableValue("maxWorkGroupSize")] =
            flutter::EncodableValue(static_cast<int64_t>(max_wg));
        m[flutter::EncodableValue("globalMemBytes")] =
            flutter::EncodableValue(static_cast<int64_t>(global_mem));
        m[flutter::EncodableValue("localMemBytes")] =
            flutter::EncodableValue(static_cast<int64_t>(local_mem));
        m[flutter::EncodableValue("maxClockMhz")] =
            flutter::EncodableValue(static_cast<int32_t>(clock_mhz));
        out.push_back(flutter::EncodableValue(std::move(m)));
    }
    r->Success(flutter::EncodableValue(std::move(out)));
}
// ── Context ───────────────────────────────────────────────────────────────────
void OpenclWebosPlugin::OnCreateContext(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t device_handle = GetInt(args, "deviceId");
    cl_device_id device = g_devices.Get(device_handle);
    if (!device) {
        r->Error("INVALID_ARG", "deviceId not found");
        return;
    }
    cl_int err = CL_SUCCESS;
    cl_context ctx = CL(clCreateContext)(
        nullptr, 1, &device, nullptr, nullptr, &err);
    if (err != CL_SUCCESS || !ctx) {
        r->Error("CL_ERROR", "clCreateContext: " + ClErrorString(err));
        return;
    }
    cl_command_queue queue = CL(clCreateCommandQueue)(ctx, device, 0, &err);
    if (err != CL_SUCCESS || !queue) {
        CL(clReleaseContext)(ctx);
        r->Error("CL_ERROR", "clCreateCommandQueue: " + ClErrorString(err));
        return;
    }
    auto* rec = new ContextRecord{ctx, device, queue};
    int64_t handle = g_contexts.Insert(rec);
    flutter::EncodableMap out;
    out[flutter::EncodableValue("contextId")] = flutter::EncodableValue(handle);
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnReleaseContext(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t handle = GetInt(args, "contextId");
    ContextRecord* rec = nullptr;
    if (!g_contexts.Remove(handle, &rec) || !rec) {
        r->Error("INVALID_ARG", "contextId not found");
        return;
    }
    // Release GPU resources before freeing the record.
    CL(clReleaseCommandQueue)(rec->queue);
    CL(clReleaseContext)(rec->context);
    delete rec;
    r->Success(flutter::EncodableValue());
}
// ── Program ───────────────────────────────────────────────────────────────────
void OpenclWebosPlugin::OnBuildProgram(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t ctx_handle = GetInt(args, "contextId");
    ContextRecord* rec = g_contexts.Get(ctx_handle);
    if (!rec) {
        r->Error("INVALID_ARG", "contextId not found");
        return;
    }
    const std::string* source = GetStr(args, "source");
    if (!source || source->empty()) {
        r->Error("INVALID_ARG", "source is required");
        return;
    }
    const std::string* opts_ptr = GetStr(args, "buildOptions");
    const char* build_opts =
        (opts_ptr && !opts_ptr->empty()) ? opts_ptr->c_str() : nullptr;
    cl_int err = CL_SUCCESS;
    const char* src_ptr = source->c_str();
    size_t      src_len = source->size();
    cl_program prog = CL(clCreateProgramWithSource)(
        rec->context, 1, &src_ptr, &src_len, &err);
    if (err != CL_SUCCESS || !prog) {
        r->Error("CL_ERROR", "clCreateProgramWithSource: " + ClErrorString(err));
        return;
    }
    err = CL(clBuildProgram)(prog, 1, &rec->device, build_opts, nullptr, nullptr);
    const bool build_ok = (err == CL_SUCCESS);
    // Always collect the build log — it includes warnings even on success.
    size_t log_size = 0;
    CL(clGetProgramBuildInfo)(prog, rec->device, CL_PROGRAM_BUILD_LOG,
                               0, nullptr, &log_size);
    std::string build_log;
    if (log_size > 1) {
        build_log.resize(log_size);
        CL(clGetProgramBuildInfo)(prog, rec->device, CL_PROGRAM_BUILD_LOG,
                                   log_size, &build_log[0], nullptr);
        if (!build_log.empty() && build_log.back() == '\0')
            build_log.pop_back();
    }
    if (!build_ok) {
        CL(clReleaseProgram)(prog);
        flutter::EncodableMap out;
        out[flutter::EncodableValue("buildStatus")] =
            flutter::EncodableValue(std::string("error"));
        out[flutter::EncodableValue("buildLog")] =
            flutter::EncodableValue(build_log);
        out[flutter::EncodableValue("error")] =
            flutter::EncodableValue(ClErrorString(err));
        r->Success(flutter::EncodableValue(std::move(out)));
        return;
    }
    int64_t prog_handle = g_programs.Insert(prog);
    flutter::EncodableMap out;
    out[flutter::EncodableValue("programId")] =
        flutter::EncodableValue(prog_handle);
    out[flutter::EncodableValue("buildStatus")] =
        flutter::EncodableValue(std::string("success"));
    out[flutter::EncodableValue("buildLog")] =
        flutter::EncodableValue(build_log);
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnReleaseProgram(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t handle = GetInt(args, "programId");
    cl_program prog = nullptr;
    if (!g_programs.Remove(handle, &prog) || !prog) {
        r->Error("INVALID_ARG", "programId not found");
        return;
    }
    CL(clReleaseProgram)(prog);
    r->Success(flutter::EncodableValue());
}
// ── Kernel ────────────────────────────────────────────────────────────────────
void OpenclWebosPlugin::OnCreateKernel(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t prog_handle = GetInt(args, "programId");
    cl_program prog = g_programs.Get(prog_handle);
    if (!prog) {
        r->Error("INVALID_ARG", "programId not found");
        return;
    }
    const std::string* name = GetStr(args, "kernelName");
    if (!name || name->empty()) {
        r->Error("INVALID_ARG", "kernelName is required");
        return;
    }
    cl_int err = CL_SUCCESS;
    cl_kernel kernel = CL(clCreateKernel)(prog, name->c_str(), &err);
    if (err != CL_SUCCESS || !kernel) {
        r->Error("CL_ERROR",
                 "clCreateKernel(" + *name + "): " + ClErrorString(err));
        return;
    }
    int64_t handle = g_kernels.Insert(kernel);
    flutter::EncodableMap out;
    out[flutter::EncodableValue("kernelId")] = flutter::EncodableValue(handle);
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnExecuteKernel(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t ctx_handle    = GetInt(args, "contextId");
    int64_t kernel_handle = GetInt(args, "kernelId");
    ContextRecord* rec = g_contexts.Get(ctx_handle);
    if (!rec) {
        r->Error("INVALID_ARG", "contextId not found");
        return;
    }
    cl_kernel kernel = g_kernels.Get(kernel_handle);
    if (!kernel) {
        r->Error("INVALID_ARG", "kernelId not found");
        return;
    }
    int64_t gws = GetInt(args, "globalWorkSize");
    if (gws <= 0) {
        r->Error("INVALID_ARG", "globalWorkSize must be > 0");
        return;
    }
    int64_t lws = GetInt(args, "localWorkSize");
    if (lws < 0) lws = 0;  // -1 (missing) is treated as 0 (driver chooses)
    const auto* kargs = GetList(args, "args");
    if (!kargs) {
        r->Error("INVALID_ARG", "args list is required");
        return;
    }
    for (cl_uint i = 0; i < static_cast<cl_uint>(kargs->size()); ++i) {
        const auto* arg_map =
            std::get_if<flutter::EncodableMap>(&(*kargs)[i]);
        if (!arg_map) {
            r->Error("INVALID_ARG",
                     "args[" + std::to_string(i) + "] must be a map");
            return;
        }
        cl_int err = CL_SUCCESS;
        auto check = [&](const char* label) -> bool {
            if (err == CL_SUCCESS) return true;
            r->Error("CL_ERROR",
                     "clSetKernelArg[" + std::to_string(i) + "] " +
                     label + ": " + ClErrorString(err));
            return false;
        };
        if (auto it = arg_map->find(flutter::EncodableValue("bufferId"));
                it != arg_map->end()) {
            int64_t buf_handle = -1;
            if (auto* v = std::get_if<int64_t>(&it->second))
                buf_handle = *v;
            else if (auto* v = std::get_if<int32_t>(&it->second))
                buf_handle = *v;
            cl_mem buf = g_buffers.Get(buf_handle);
            if (!buf) {
                r->Error("INVALID_ARG",
                         "args[" + std::to_string(i) + "].bufferId not found");
                return;
            }
            err = CL(clSetKernelArg)(kernel, i, sizeof(cl_mem), &buf);
            if (!check("buffer")) return;
            continue;
        }
        if (auto it = arg_map->find(flutter::EncodableValue("int32"));
                it != arg_map->end()) {
            int32_t val = 0;
            if (auto* v = std::get_if<int32_t>(&it->second))      val = *v;
            else if (auto* v = std::get_if<int64_t>(&it->second))
                val = static_cast<int32_t>(*v);
            err = CL(clSetKernelArg)(kernel, i, sizeof(int32_t), &val);
            if (!check("int32")) return;
            continue;
        }
        if (auto it = arg_map->find(flutter::EncodableValue("float"));
                it != arg_map->end()) {
            // EncodableValue has no float; Dart sends floats as double.
            float val = 0.0f;
            if (auto* v = std::get_if<double>(&it->second))
                val = static_cast<float>(*v);
            err = CL(clSetKernelArg)(kernel, i, sizeof(float), &val);
            if (!check("float")) return;
            continue;
        }
        if (auto it = arg_map->find(flutter::EncodableValue("int64"));
                it != arg_map->end()) {
            int64_t val = 0;
            if (auto* v = std::get_if<int64_t>(&it->second))      val = *v;
            else if (auto* v = std::get_if<int32_t>(&it->second)) val = *v;
            err = CL(clSetKernelArg)(kernel, i, sizeof(int64_t), &val);
            if (!check("int64")) return;
            continue;
        }
        if (auto it = arg_map->find(flutter::EncodableValue("localBytes"));
                it != arg_map->end()) {
            int64_t bytes = 0;
            if (auto* v = std::get_if<int64_t>(&it->second))      bytes = *v;
            else if (auto* v = std::get_if<int32_t>(&it->second)) bytes = *v;
            if (bytes <= 0) {
                r->Error("INVALID_ARG",
                         "args[" + std::to_string(i) +
                         "].localBytes must be > 0");
                return;
            }
            err = CL(clSetKernelArg)(kernel, i,
                                      static_cast<size_t>(bytes), nullptr);
            if (!check("local")) return;
            continue;
        }
        r->Error("INVALID_ARG",
                 "args[" + std::to_string(i) +
                 "] must contain one of: bufferId, int32, float, int64,"
                 " localBytes");
        return;
    }
    size_t gws_sz = static_cast<size_t>(gws);
    size_t lws_sz = static_cast<size_t>(lws);
    const size_t* lws_ptr = (lws > 0) ? &lws_sz : nullptr;
    cl_int err = CL(clEnqueueNDRangeKernel)(
        rec->queue, kernel, 1, nullptr, &gws_sz, lws_ptr, 0, nullptr, nullptr);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clEnqueueNDRangeKernel: " + ClErrorString(err));
        return;
    }
    err = CL(clFinish)(rec->queue);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clFinish: " + ClErrorString(err));
        return;
    }
    r->Success(flutter::EncodableValue());
}
void OpenclWebosPlugin::OnReleaseKernel(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t handle = GetInt(args, "kernelId");
    cl_kernel k = nullptr;
    if (!g_kernels.Remove(handle, &k) || !k) {
        r->Error("INVALID_ARG", "kernelId not found");
        return;
    }
    CL(clReleaseKernel)(k);
    r->Success(flutter::EncodableValue());
}
// ── Buffer ────────────────────────────────────────────────────────────────────
void OpenclWebosPlugin::OnCreateBuffer(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t ctx_handle = GetInt(args, "contextId");
    ContextRecord* rec = g_contexts.Get(ctx_handle);
    if (!rec) {
        r->Error("INVALID_ARG", "contextId not found");
        return;
    }
    int64_t size_bytes = GetInt(args, "sizeBytes");
    if (size_bytes <= 0) {
        r->Error("INVALID_ARG", "sizeBytes must be > 0");
        return;
    }
    cl_mem_flags mem_flags = CL_MEM_READ_WRITE;
    const std::string* flags_str = GetStr(args, "flags");
    if (flags_str) {
        if      (*flags_str == "read_only")  mem_flags = CL_MEM_READ_ONLY;
        else if (*flags_str == "write_only") mem_flags = CL_MEM_WRITE_ONLY;
    }
    cl_int err = CL_SUCCESS;
    cl_mem buf = CL(clCreateBuffer)(rec->context, mem_flags,
                                     static_cast<size_t>(size_bytes),
                                     nullptr, &err);
    if (err != CL_SUCCESS || !buf) {
        r->Error("CL_ERROR", "clCreateBuffer: " + ClErrorString(err));
        return;
    }
    int64_t handle = g_buffers.Insert(buf);
    flutter::EncodableMap out;
    out[flutter::EncodableValue("bufferId")] = flutter::EncodableValue(handle);
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnWriteBuffer(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t ctx_handle = GetInt(args, "contextId");
    int64_t buf_handle = GetInt(args, "bufferId");
    ContextRecord* rec = g_contexts.Get(ctx_handle);
    if (!rec) { r->Error("INVALID_ARG", "contextId not found"); return; }
    cl_mem buf = g_buffers.Get(buf_handle);
    if (!buf)  { r->Error("INVALID_ARG", "bufferId not found");  return; }
    const auto* data_list = GetList(args, "data");
    if (!data_list || data_list->empty()) {
        r->Error("INVALID_ARG", "data must be a non-empty list");
        return;
    }
    // Convert List<double> to float32. EncodableValue carries no float type.
    std::vector<float> floats;
    floats.reserve(data_list->size());
    for (const auto& v : *data_list) {
        if (auto* d = std::get_if<double>(&v))
            floats.push_back(static_cast<float>(*d));
        else
            floats.push_back(0.0f);
    }
    int64_t offset_bytes = GetInt(args, "offset");
    if (offset_bytes < 0) offset_bytes = 0;
    cl_int err = CL(clEnqueueWriteBuffer)(
        rec->queue, buf, CL_TRUE,
        static_cast<size_t>(offset_bytes),
        floats.size() * sizeof(float),
        floats.data(),
        0, nullptr, nullptr);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clEnqueueWriteBuffer: " + ClErrorString(err));
        return;
    }
    r->Success(flutter::EncodableValue());
}
void OpenclWebosPlugin::OnReadBuffer(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t ctx_handle = GetInt(args, "contextId");
    int64_t buf_handle = GetInt(args, "bufferId");
    ContextRecord* rec = g_contexts.Get(ctx_handle);
    if (!rec) { r->Error("INVALID_ARG", "contextId not found"); return; }
    cl_mem buf = g_buffers.Get(buf_handle);
    if (!buf)  { r->Error("INVALID_ARG", "bufferId not found");  return; }
    int64_t count = GetInt(args, "count");
    if (count <= 0) {
        r->Error("INVALID_ARG", "count must be > 0");
        return;
    }
    int64_t offset_bytes = GetInt(args, "offset");
    if (offset_bytes < 0) offset_bytes = 0;
    std::vector<float> floats(static_cast<size_t>(count));
    cl_int err = CL(clEnqueueReadBuffer)(
        rec->queue, buf, CL_TRUE,
        static_cast<size_t>(offset_bytes),
        floats.size() * sizeof(float),
        floats.data(),
        0, nullptr, nullptr);
    if (err != CL_SUCCESS) {
        r->Error("CL_ERROR", "clEnqueueReadBuffer: " + ClErrorString(err));
        return;
    }
    // Widen float32 to double; the standard method codec has no float type.
    flutter::EncodableList out;
    out.reserve(floats.size());
    for (float f : floats)
        out.push_back(flutter::EncodableValue(static_cast<double>(f)));
    r->Success(flutter::EncodableValue(std::move(out)));
}
void OpenclWebosPlugin::OnReleaseBuffer(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> r)
{
    int64_t handle = GetInt(args, "bufferId");
    cl_mem buf = nullptr;
    if (!g_buffers.Remove(handle, &buf) || !buf) {
        r->Error("INVALID_ARG", "bufferId not found");
        return;
    }
    CL(clReleaseMemObject)(buf);
    r->Success(flutter::EncodableValue());
}
// ── C export ──────────────────────────────────────────────────────────────────
void OpenclWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar)
{
    OpenclWebosPlugin::RegisterWithRegistrar(
        flutter::PluginRegistrarManager::GetInstance()
            ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}

