// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// OpenCV 4.9 compatibility shim for dartcv calib3d.
//
// Compiled INSTEAD OF src/dartcv/dartcv/calib3d/calib3d.cpp.
//
// Three cv::fisheye APIs first appear in OpenCV 4.10 and are absent on
// webOS TVs (OpenCV 4.9).  We rename them before including the upstream
// source so that translation unit compiles cleanly, then provide
// 4.9-compatible implementations under the original symbol names.
//
// Shimmed APIs:
//   cv_fisheye_distortPoints_1   6-arg overload (OpenCV 4.10)
//   cv_fisheye_solvePnP          (OpenCV 4.10) — falls back to cv::solvePnP
//   cv_fisheye_solvePnPRansac    (OpenCV 4.10) — falls back to cv::solvePnPRansac

// Rename the three broken symbols before including upstream.
#define cv_fisheye_distortPoints_1   _dartcv_webos_unused_fisheye_distortPoints_1
#define cv_fisheye_solvePnP          _dartcv_webos_unused_fisheye_solvePnP
#define cv_fisheye_solvePnPRansac    _dartcv_webos_unused_fisheye_solvePnPRansac

// Include upstream — all other calib3d functions compile verbatim.
// The three renamed bodies call inline no-op stubs from calib3d.hpp and are
// stripped by the linker as unreferenced dead code.
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wreturn-type"
#include "dartcv/calib3d/calib3d.cpp"  // NOLINT — intentional .cpp include
#pragma GCC diagnostic pop

#undef cv_fisheye_distortPoints_1
#undef cv_fisheye_solvePnP
#undef cv_fisheye_solvePnPRansac

// OpenCV 4.9-compatible implementations:
#include "dartcv/calib3d/calib3d.h"
#include <opencv2/calib3d.hpp>
#include <opencv2/core.hpp>

// cv_fisheye_distortPoints_1 — 6-arg form (Kundistorted, OpenCV 4.10).
// Normalises undistorted points through Kundistorted^-1, then calls the
// 5-arg cv::fisheye::distortPoints available in OpenCV 4.9.
CvStatus* cv_fisheye_distortPoints_1(
    MatIn undistorted,
    MatOut distorted,
    MatIn Kundistorted,
    MatIn K,
    MatIn D,
    double alpha,
    CvCallback_0 callback
) {
    BEGIN_WRAP
    const cv::Mat& src   = CVDEREF(undistorted);
    const cv::Mat& Ku    = CVDEREF(Kundistorted);
    const cv::Mat& K_mat = CVDEREF(K);
    const cv::Mat& D_mat = CVDEREF(D);

    // If Kundistorted is empty or identity, skip normalisation.
    bool is_identity = Ku.empty();
    if (!is_identity) {
        cv::Mat eye = cv::Mat::eye(3, 3, Ku.type());
        is_identity = (cv::norm(Ku - eye) < 1e-9);
    }

    if (is_identity) {
        cv::fisheye::distortPoints(src, CVDEREF(distorted), K_mat, D_mat, alpha);
    } else {
        cv::Mat Ku_inv;
        cv::invert(Ku, Ku_inv, cv::DECOMP_LU);

        cv::Mat tmp = src.reshape(2, (int)src.total());
        tmp.convertTo(tmp, CV_32FC2);
        std::vector<cv::Point2f> src_pts(
            reinterpret_cast<cv::Point2f*>(tmp.data),
            reinterpret_cast<cv::Point2f*>(tmp.data) + tmp.total());

        std::vector<cv::Point2f> norm_pts;
        norm_pts.reserve(src_pts.size());
        for (const auto& p : src_pts) {
            double w = Ku_inv.at<double>(2,0)*p.x
                     + Ku_inv.at<double>(2,1)*p.y
                     + Ku_inv.at<double>(2,2);
            if (std::abs(w) < 1e-10) w = 1.0;
            norm_pts.emplace_back(
                static_cast<float>(
                    (Ku_inv.at<double>(0,0)*p.x + Ku_inv.at<double>(0,1)*p.y
                     + Ku_inv.at<double>(0,2)) / w),
                static_cast<float>(
                    (Ku_inv.at<double>(1,0)*p.x + Ku_inv.at<double>(1,1)*p.y
                     + Ku_inv.at<double>(1,2)) / w));
        }
        cv::Mat norm_mat(norm_pts, false);
        cv::fisheye::distortPoints(norm_mat, CVDEREF(distorted), K_mat, D_mat, alpha);
    }
    if (callback) callback();
    END_WRAP
}

// cv_fisheye_solvePnP — added OpenCV 4.10.
// Falls back to cv::solvePnP (pinhole); acceptable for typical aruco distances.
CvStatus* cv_fisheye_solvePnP(
    MatIn objectPoints,
    MatIn imagePoints,
    MatIn cameraMatrix,
    MatIn distCoeffs,
    MatOut rvec,
    MatOut tvec,
    bool useExtrinsicGuess,
    int flags,
    TermCriteria criteria,
    bool* rval,
    CvCallback_0 callback
) {
    BEGIN_WRAP
    const int safe_flags = (flags >= 0 && flags <= 8) ? flags : cv::SOLVEPNP_ITERATIVE;
    *rval = cv::solvePnP(
        CVDEREF(objectPoints), CVDEREF(imagePoints),
        CVDEREF(cameraMatrix), CVDEREF(distCoeffs),
        CVDEREF(rvec), CVDEREF(tvec),
        useExtrinsicGuess, safe_flags);
    if (callback) callback();
    END_WRAP
}

// cv_fisheye_solvePnPRansac — added OpenCV 4.10.
// Falls back to cv::solvePnPRansac (pinhole).
CvStatus* cv_fisheye_solvePnPRansac(
    MatIn objectPoints,
    MatIn imagePoints,
    MatIn cameraMatrix,
    MatIn distCoeffs,
    MatOut rvec,
    MatOut tvec,
    bool useExtrinsicGuess,
    int iterationsCount,
    float reprojectionError,
    double confidence,
    MatOut inliers,
    int flags,
    TermCriteria criteria,
    bool* rval,
    CvCallback_0 callback
) {
    BEGIN_WRAP
    const int safe_flags = (flags >= 0 && flags <= 8) ? flags : cv::SOLVEPNP_ITERATIVE;
    *rval = cv::solvePnPRansac(
        CVDEREF(objectPoints), CVDEREF(imagePoints),
        CVDEREF(cameraMatrix), CVDEREF(distCoeffs),
        CVDEREF(rvec), CVDEREF(tvec),
        useExtrinsicGuess, iterationsCount,
        reprojectionError, confidence,
        CVDEREF(inliers), safe_flags);
    if (callback) callback();
    END_WRAP
}
