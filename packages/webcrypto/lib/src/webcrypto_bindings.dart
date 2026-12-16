// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// WebCrypto BoringSSL bindings for webOS.
//
// Replaces webcrypto's @Native/@DefaultAsset bindings (which require the Dart
// native assets system, unavailable on webOS) with the standard Flutter plugin
// DynamicLibrary + lookupFunction pattern used by every other webOS FFI plugin.
//
// Usage:
//   final ssl = WebCryptoBindings(DynamicLibrary.open('/path/to/libwebcrypto.so'));
//   ssl.RAND_bytes(out, len);

// ignore_for_file: non_constant_identifier_names
// ignore_for_file: camel_case_types
// ignore_for_file: constant_identifier_names
// ignore_for_file: unused_element
// ignore_for_file: unused_field
// ignore_for_file: type=lint

import 'dart:ffi' as ffi;

// ── Type aliases (copied verbatim from webcrypto generated_bindings.dart) ────

typedef BIGNUM = bignum_st;
typedef BN_CTX = bignum_ctx;
typedef BN_GENCB = bn_gencb_st;
typedef CBB = cbb_st;
typedef CBS = cbs_st;
typedef EC_GROUP = ec_group_st;
typedef EC_KEY = ec_key_st;
typedef EC_POINT = ec_point_st;
typedef ECDSA_SIG = ecdsa_sig_st;
typedef ENGINE = engine_st;
typedef EVP_AEAD = evp_aead_st;
typedef EVP_AEAD_CTX = evp_aead_ctx_st;
typedef EVP_CIPHER = evp_cipher_st;
typedef EVP_CIPHER_CTX = evp_cipher_ctx_st;
typedef EVP_MD = env_md_st;
typedef EVP_MD_CTX = env_md_ctx_st;
typedef EVP_PKEY = evp_pkey_st;
typedef EVP_PKEY_CTX = evp_pkey_ctx_st;
typedef HMAC_CTX = hmac_ctx_st;
typedef RSA = rsa_st;

// ── Opaque structs ────────────────────────────────────────────────────────────

final class bignum_st extends ffi.Opaque {}

final class bignum_ctx extends ffi.Opaque {}

final class bn_gencb_st extends ffi.Opaque {}

final class ec_group_st extends ffi.Opaque {}

final class ec_key_st extends ffi.Opaque {}

final class ec_point_st extends ffi.Opaque {}

final class ecdsa_sig_st extends ffi.Opaque {}

final class engine_st extends ffi.Opaque {}

final class env_md_ctx_st extends ffi.Opaque {}

final class env_md_st extends ffi.Opaque {}

final class evp_aead_ctx_st extends ffi.Opaque {}

final class evp_aead_st extends ffi.Opaque {}

final class evp_cipher_ctx_st extends ffi.Opaque {}

final class evp_cipher_st extends ffi.Opaque {}

final class evp_pkey_ctx_st extends ffi.Opaque {}

final class evp_pkey_st extends ffi.Opaque {}

final class hmac_ctx_st extends ffi.Opaque {}

final class rsa_st extends ffi.Opaque {}

// CBS is a struct (has fields)
final class cbs_st extends ffi.Struct {
  external ffi.Pointer<ffi.Uint8> data;
  @ffi.Size()
  external int len;
}

// CBB is opaque at the Dart level (we only pass pointers; webcrypto.c exposes
// webcrypto_get_CBB_size() so Dart can allocate the right amount of memory).
final class cbb_st extends ffi.Opaque {}

// ── Constants ─────────────────────────────────────────────────────────────────

const int AES_BLOCK_SIZE = 16;
const int EC_PKEY_NO_PUBKEY = 2;
const int ERR_LIB_HKDF = 31;
const int EVP_PKEY_EC = 408;
const int EVP_PKEY_RSA = 6;
const int HKDF_R_OUTPUT_TOO_LARGE = 100;
const int NID_X9_62_prime256v1 = 415;
const int NID_secp384r1 = 715;
const int NID_secp521r1 = 716;
const int RSA_PKCS1_OAEP_PADDING = 4;
const int RSA_PKCS1_PADDING = 1;
const int RSA_PKCS1_PSS_PADDING = 6;

// point_conversion_form_t
abstract class point_conversion_form_t {
  static const int POINT_CONVERSION_COMPRESSED = 2;
  static const int POINT_CONVERSION_UNCOMPRESSED = 4;
  static const int POINT_CONVERSION_HYBRID = 6;
}

// ── WebCryptoBindings ─────────────────────────────────────────────────────────
//
// Each function is looked up once in the constructor and stored as a Dart
// callable. All symbol names are prefixed with "webcrypto_" because BoringSSL
// was compiled with -DBORINGSSL_PREFIX=webcrypto.

class WebCryptoBindings {
  final ffi.DynamicLibrary _lib;

  /// Public accessor to the underlying [DynamicLibrary].
  ///
  /// Used by generated_bindings_webos.dart and impl_ffi.utils.dart to obtain
  /// raw function pointers (e.g. for NativeFinalizer) without @Native.
  ffi.DynamicLibrary get lib => _lib;

  WebCryptoBindings(ffi.DynamicLibrary lib) : _lib = lib {
    _init();
  }

  void _init() {
    // ── CBB size helper ──────────────────────────────────────────────────────
    webcrypto_get_CBB_size = _lib
        .lookupFunction<ffi.Size Function(), int Function()>(
          'webcrypto_get_CBB_size',
        );

    // ── BIGNUM ───────────────────────────────────────────────────────────────
    BN_add = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_BN_add');

    BN_bin2bn = _lib
        .lookupFunction<
          ffi.Pointer<BIGNUM> Function(
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<BIGNUM>,
          ),
          ffi.Pointer<BIGNUM> Function(
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_BN_bin2bn');

    BN_bn2bin_padded = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(ffi.Pointer<ffi.Uint8>, int, ffi.Pointer<BIGNUM>)
        >('webcrypto_BN_bn2bin_padded');

    BN_cmp = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>),
          int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>)
        >('webcrypto_BN_cmp');

    BN_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<BIGNUM>),
          void Function(ffi.Pointer<BIGNUM>)
        >('webcrypto_BN_free');

    BN_lshift = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>, ffi.Int),
          int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>, int)
        >('webcrypto_BN_lshift');

    BN_new = _lib
        .lookupFunction<
          ffi.Pointer<BIGNUM> Function(),
          ffi.Pointer<BIGNUM> Function()
        >('webcrypto_BN_new');

    BN_num_bytes = _lib
        .lookupFunction<
          ffi.UnsignedInt Function(ffi.Pointer<BIGNUM>),
          int Function(ffi.Pointer<BIGNUM>)
        >('webcrypto_BN_num_bytes');

    BN_set_word = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<BIGNUM>, ffi.UintPtr),
          int Function(ffi.Pointer<BIGNUM>, int)
        >('webcrypto_BN_set_word');

    BN_sub = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_BN_sub');

    BN_value_one = _lib
        .lookupFunction<
          ffi.Pointer<BIGNUM> Function(),
          ffi.Pointer<BIGNUM> Function()
        >('webcrypto_BN_value_one');

    // ── CBB ──────────────────────────────────────────────────────────────────
    CBB_cleanup = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<CBB>),
          void Function(ffi.Pointer<CBB>)
        >('webcrypto_CBB_cleanup');

    CBB_data = _lib
        .lookupFunction<
          ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<CBB>),
          ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<CBB>)
        >('webcrypto_CBB_data');

    CBB_flush = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<CBB>),
          int Function(ffi.Pointer<CBB>)
        >('webcrypto_CBB_flush');

    CBB_init = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<CBB>, ffi.Size),
          int Function(ffi.Pointer<CBB>, int)
        >('webcrypto_CBB_init');

    CBB_len = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<CBB>),
          int Function(ffi.Pointer<CBB>)
        >('webcrypto_CBB_len');

    CBB_zero = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<CBB>),
          void Function(ffi.Pointer<CBB>)
        >('webcrypto_CBB_zero');

    // ── CRYPTO ───────────────────────────────────────────────────────────────
    CRYPTO_memcmp = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<ffi.Void>,
            ffi.Pointer<ffi.Void>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>, int)
        >('webcrypto_CRYPTO_memcmp');

    // ── ECDH ─────────────────────────────────────────────────────────────────
    ECDH_compute_key = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<ffi.Void>,
            ffi.Size,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<EC_KEY>,
            ffi.Pointer<
              ffi.NativeFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Size,
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Size>,
                )
              >
            >,
          ),
          int Function(
            ffi.Pointer<ffi.Void>,
            int,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<EC_KEY>,
            ffi.Pointer<
              ffi.NativeFunction<
                ffi.Pointer<ffi.Void> Function(
                  ffi.Pointer<ffi.Void>,
                  ffi.Size,
                  ffi.Pointer<ffi.Void>,
                  ffi.Pointer<ffi.Size>,
                )
              >
            >,
          )
        >('webcrypto_ECDH_compute_key');

    // ── ECDSA_SIG ────────────────────────────────────────────────────────────
    ECDSA_SIG_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<ECDSA_SIG>),
          void Function(ffi.Pointer<ECDSA_SIG>)
        >('webcrypto_ECDSA_SIG_free');

    ECDSA_SIG_get0 = _lib
        .lookupFunction<
          ffi.Void Function(
            ffi.Pointer<ECDSA_SIG>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          ),
          void Function(
            ffi.Pointer<ECDSA_SIG>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          )
        >('webcrypto_ECDSA_SIG_get0');

    ECDSA_SIG_marshal = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<CBB>, ffi.Pointer<ECDSA_SIG>),
          int Function(ffi.Pointer<CBB>, ffi.Pointer<ECDSA_SIG>)
        >('webcrypto_ECDSA_SIG_marshal');

    ECDSA_SIG_new = _lib
        .lookupFunction<
          ffi.Pointer<ECDSA_SIG> Function(),
          ffi.Pointer<ECDSA_SIG> Function()
        >('webcrypto_ECDSA_SIG_new');

    ECDSA_SIG_parse = _lib
        .lookupFunction<
          ffi.Pointer<ECDSA_SIG> Function(ffi.Pointer<CBS>),
          ffi.Pointer<ECDSA_SIG> Function(ffi.Pointer<CBS>)
        >('webcrypto_ECDSA_SIG_parse');

    // ── EC_GROUP ──────────────────────────────────────────────────────────────
    EC_GROUP_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EC_GROUP>),
          void Function(ffi.Pointer<EC_GROUP>)
        >('webcrypto_EC_GROUP_free');

    EC_GROUP_get0_order = _lib
        .lookupFunction<
          ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_GROUP>),
          ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_GROUP>)
        >('webcrypto_EC_GROUP_get0_order');

    EC_GROUP_get_curve_name = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EC_GROUP>),
          int Function(ffi.Pointer<EC_GROUP>)
        >('webcrypto_EC_GROUP_get_curve_name');

    EC_GROUP_get_degree = _lib
        .lookupFunction<
          ffi.UnsignedInt Function(ffi.Pointer<EC_GROUP>),
          int Function(ffi.Pointer<EC_GROUP>)
        >('webcrypto_EC_GROUP_get_degree');

    EC_GROUP_new_by_curve_name = _lib
        .lookupFunction<
          ffi.Pointer<EC_GROUP> Function(ffi.Int),
          ffi.Pointer<EC_GROUP> Function(int)
        >('webcrypto_EC_GROUP_new_by_curve_name');

    // ── EC_KEY ────────────────────────────────────────────────────────────────
    EC_KEY_check_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EC_KEY>),
          int Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_check_key');

    EC_KEY_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EC_KEY>),
          void Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_free');

    EC_KEY_generate_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EC_KEY>),
          int Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_generate_key');

    EC_KEY_get0_group = _lib
        .lookupFunction<
          ffi.Pointer<EC_GROUP> Function(ffi.Pointer<EC_KEY>),
          ffi.Pointer<EC_GROUP> Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_get0_group');

    EC_KEY_get0_private_key = _lib
        .lookupFunction<
          ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_KEY>),
          ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_get0_private_key');

    EC_KEY_get0_public_key = _lib
        .lookupFunction<
          ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_KEY>),
          ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_get0_public_key');

    EC_KEY_get_enc_flags = _lib
        .lookupFunction<
          ffi.UnsignedInt Function(ffi.Pointer<EC_KEY>),
          int Function(ffi.Pointer<EC_KEY>)
        >('webcrypto_EC_KEY_get_enc_flags');

    EC_KEY_new_by_curve_name = _lib
        .lookupFunction<
          ffi.Pointer<EC_KEY> Function(ffi.Int),
          ffi.Pointer<EC_KEY> Function(int)
        >('webcrypto_EC_KEY_new_by_curve_name');

    EC_KEY_set_enc_flags = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EC_KEY>, ffi.UnsignedInt),
          void Function(ffi.Pointer<EC_KEY>, int)
        >('webcrypto_EC_KEY_set_enc_flags');

    EC_KEY_set_private_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<BIGNUM>),
          int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<BIGNUM>)
        >('webcrypto_EC_KEY_set_private_key');

    EC_KEY_set_public_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<EC_POINT>),
          int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<EC_POINT>)
        >('webcrypto_EC_KEY_set_public_key');

    EC_KEY_set_public_key_affine_coordinates = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EC_KEY>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<EC_KEY>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_EC_KEY_set_public_key_affine_coordinates');

    // ── EC_POINT ──────────────────────────────────────────────────────────────
    EC_POINT_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EC_POINT>),
          void Function(ffi.Pointer<EC_POINT>)
        >('webcrypto_EC_POINT_free');

    EC_POINT_get_affine_coordinates_GFp = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BN_CTX>,
          ),
          int Function(
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BN_CTX>,
          )
        >('webcrypto_EC_POINT_get_affine_coordinates_GFp');

    EC_POINT_new = _lib
        .lookupFunction<
          ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_GROUP>),
          ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_GROUP>)
        >('webcrypto_EC_POINT_new');

    EC_POINT_oct2point = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<BN_CTX>,
          ),
          int Function(
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<BN_CTX>,
          )
        >('webcrypto_EC_POINT_oct2point');

    EC_POINT_point2cbb = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<CBB>,
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            ffi.UnsignedInt,
            ffi.Pointer<BN_CTX>,
          ),
          int Function(
            ffi.Pointer<CBB>,
            ffi.Pointer<EC_GROUP>,
            ffi.Pointer<EC_POINT>,
            int,
            ffi.Pointer<BN_CTX>,
          )
        >('webcrypto_EC_POINT_point2cbb');

    // ── ERR ───────────────────────────────────────────────────────────────────
    ERR_clear_error = _lib.lookupFunction<ffi.Void Function(), void Function()>(
      'webcrypto_ERR_clear_error',
    );

    ERR_error_string_n = _lib
        .lookupFunction<
          ffi.Pointer<ffi.Char> Function(
            ffi.Uint32,
            ffi.Pointer<ffi.Char>,
            ffi.Size,
          ),
          ffi.Pointer<ffi.Char> Function(int, ffi.Pointer<ffi.Char>, int)
        >('webcrypto_ERR_error_string_n');

    ERR_get_error = _lib.lookupFunction<ffi.Uint32 Function(), int Function()>(
      'webcrypto_ERR_get_error',
    );

    ERR_peek_error = _lib.lookupFunction<ffi.Uint32 Function(), int Function()>(
      'webcrypto_ERR_peek_error',
    );

    // ── EVP_AEAD ──────────────────────────────────────────────────────────────
    EVP_aead_aes_128_gcm = _lib
        .lookupFunction<
          ffi.Pointer<EVP_AEAD> Function(),
          ffi.Pointer<EVP_AEAD> Function()
        >('webcrypto_EVP_aead_aes_128_gcm');

    EVP_aead_aes_256_gcm = _lib
        .lookupFunction<
          ffi.Pointer<EVP_AEAD> Function(),
          ffi.Pointer<EVP_AEAD> Function()
        >('webcrypto_EVP_aead_aes_256_gcm');

    EVP_AEAD_CTX_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EVP_AEAD_CTX>),
          void Function(ffi.Pointer<EVP_AEAD_CTX>)
        >('webcrypto_EVP_AEAD_CTX_free');

    EVP_AEAD_CTX_new = _lib
        .lookupFunction<
          ffi.Pointer<EVP_AEAD_CTX> Function(
            ffi.Pointer<EVP_AEAD>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Size,
          ),
          ffi.Pointer<EVP_AEAD_CTX> Function(
            ffi.Pointer<EVP_AEAD>,
            ffi.Pointer<ffi.Uint8>,
            int,
            int,
          )
        >('webcrypto_EVP_AEAD_CTX_new');

    EVP_AEAD_CTX_open = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_AEAD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(
            ffi.Pointer<EVP_AEAD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_AEAD_CTX_open');

    EVP_AEAD_CTX_seal = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_AEAD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(
            ffi.Pointer<EVP_AEAD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_AEAD_CTX_seal');

    EVP_AEAD_key_length = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_AEAD>),
          int Function(ffi.Pointer<EVP_AEAD>)
        >('webcrypto_EVP_AEAD_key_length');

    EVP_AEAD_max_overhead = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_AEAD>),
          int Function(ffi.Pointer<EVP_AEAD>)
        >('webcrypto_EVP_AEAD_max_overhead');

    EVP_AEAD_max_tag_len = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_AEAD>),
          int Function(ffi.Pointer<EVP_AEAD>)
        >('webcrypto_EVP_AEAD_max_tag_len');

    EVP_AEAD_nonce_length = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_AEAD>),
          int Function(ffi.Pointer<EVP_AEAD>)
        >('webcrypto_EVP_AEAD_nonce_length');

    // ── EVP_CIPHER ────────────────────────────────────────────────────────────
    EVP_aes_128_cbc = _lib
        .lookupFunction<
          ffi.Pointer<EVP_CIPHER> Function(),
          ffi.Pointer<EVP_CIPHER> Function()
        >('webcrypto_EVP_aes_128_cbc');

    EVP_aes_128_ctr = _lib
        .lookupFunction<
          ffi.Pointer<EVP_CIPHER> Function(),
          ffi.Pointer<EVP_CIPHER> Function()
        >('webcrypto_EVP_aes_128_ctr');

    EVP_aes_256_cbc = _lib
        .lookupFunction<
          ffi.Pointer<EVP_CIPHER> Function(),
          ffi.Pointer<EVP_CIPHER> Function()
        >('webcrypto_EVP_aes_256_cbc');

    EVP_aes_256_ctr = _lib
        .lookupFunction<
          ffi.Pointer<EVP_CIPHER> Function(),
          ffi.Pointer<EVP_CIPHER> Function()
        >('webcrypto_EVP_aes_256_ctr');

    EVP_CIPHER_block_size = _lib
        .lookupFunction<
          ffi.UnsignedInt Function(ffi.Pointer<EVP_CIPHER>),
          int Function(ffi.Pointer<EVP_CIPHER>)
        >('webcrypto_EVP_CIPHER_block_size');

    EVP_CIPHER_CTX_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EVP_CIPHER_CTX>),
          void Function(ffi.Pointer<EVP_CIPHER_CTX>)
        >('webcrypto_EVP_CIPHER_CTX_free');

    EVP_CIPHER_CTX_new = _lib
        .lookupFunction<
          ffi.Pointer<EVP_CIPHER_CTX> Function(),
          ffi.Pointer<EVP_CIPHER_CTX> Function()
        >('webcrypto_EVP_CIPHER_CTX_new');

    EVP_CipherFinal_ex = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Int>,
          ),
          int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Int>,
          )
        >('webcrypto_EVP_CipherFinal_ex');

    EVP_CipherInit_ex = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<EVP_CIPHER>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Int,
          ),
          int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<EVP_CIPHER>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_CipherInit_ex');

    EVP_CIPHER_iv_length = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_CIPHER>),
          int Function(ffi.Pointer<EVP_CIPHER>)
        >('webcrypto_EVP_CIPHER_iv_length');

    EVP_CipherUpdate = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Int>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Int,
          ),
          int Function(
            ffi.Pointer<EVP_CIPHER_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Int>,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_CipherUpdate');

    // ── EVP_MD / Digest ───────────────────────────────────────────────────────
    EVP_sha1 = _lib
        .lookupFunction<
          ffi.Pointer<EVP_MD> Function(),
          ffi.Pointer<EVP_MD> Function()
        >('webcrypto_EVP_sha1');

    EVP_sha256 = _lib
        .lookupFunction<
          ffi.Pointer<EVP_MD> Function(),
          ffi.Pointer<EVP_MD> Function()
        >('webcrypto_EVP_sha256');

    EVP_sha384 = _lib
        .lookupFunction<
          ffi.Pointer<EVP_MD> Function(),
          ffi.Pointer<EVP_MD> Function()
        >('webcrypto_EVP_sha384');

    EVP_sha512 = _lib
        .lookupFunction<
          ffi.Pointer<EVP_MD> Function(),
          ffi.Pointer<EVP_MD> Function()
        >('webcrypto_EVP_sha512');

    EVP_DigestFinal = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>,
          ),
          int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Uint32>,
          )
        >('webcrypto_EVP_DigestFinal');

    EVP_DigestInit = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<EVP_MD>),
          int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<EVP_MD>)
        >('webcrypto_EVP_DigestInit');

    EVP_DigestSignFinal = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
          ),
          int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
          )
        >('webcrypto_EVP_DigestSignFinal');

    EVP_DigestSignInit = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<EVP_PKEY>,
          ),
          int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<EVP_PKEY>,
          )
        >('webcrypto_EVP_DigestSignInit');

    EVP_DigestSignUpdate = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Void>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
        >('webcrypto_EVP_DigestSignUpdate');

    EVP_DigestUpdate = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Void>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
        >('webcrypto_EVP_DigestUpdate');

    EVP_DigestVerifyFinal = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Uint8>, int)
        >('webcrypto_EVP_DigestVerifyFinal');

    EVP_DigestVerifyInit = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<EVP_PKEY>,
          ),
          int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
            ffi.Pointer<EVP_PKEY>,
          )
        >('webcrypto_EVP_DigestVerifyInit');

    EVP_DigestVerifyUpdate = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_MD_CTX>,
            ffi.Pointer<ffi.Void>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
        >('webcrypto_EVP_DigestVerifyUpdate');

    EVP_MD_CTX_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EVP_MD_CTX>),
          void Function(ffi.Pointer<EVP_MD_CTX>)
        >('webcrypto_EVP_MD_CTX_free');

    EVP_MD_CTX_new = _lib
        .lookupFunction<
          ffi.Pointer<EVP_MD_CTX> Function(),
          ffi.Pointer<EVP_MD_CTX> Function()
        >('webcrypto_EVP_MD_CTX_new');

    EVP_MD_CTX_size = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_MD_CTX>),
          int Function(ffi.Pointer<EVP_MD_CTX>)
        >('webcrypto_EVP_MD_CTX_size');

    EVP_MD_size = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<EVP_MD>),
          int Function(ffi.Pointer<EVP_MD>)
        >('webcrypto_EVP_MD_size');

    // ── EVP_PKEY ──────────────────────────────────────────────────────────────
    EVP_marshal_private_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>),
          int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_marshal_private_key');

    EVP_marshal_public_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>),
          int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_marshal_public_key');

    EVP_parse_private_key = _lib
        .lookupFunction<
          ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>),
          ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>)
        >('webcrypto_EVP_parse_private_key');

    EVP_parse_public_key = _lib
        .lookupFunction<
          ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>),
          ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>)
        >('webcrypto_EVP_parse_public_key');

    EVP_PKEY_CTX_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EVP_PKEY_CTX>),
          void Function(ffi.Pointer<EVP_PKEY_CTX>)
        >('webcrypto_EVP_PKEY_CTX_free');

    EVP_PKEY_CTX_new = _lib
        .lookupFunction<
          ffi.Pointer<EVP_PKEY_CTX> Function(
            ffi.Pointer<EVP_PKEY>,
            ffi.Pointer<ENGINE>,
          ),
          ffi.Pointer<EVP_PKEY_CTX> Function(
            ffi.Pointer<EVP_PKEY>,
            ffi.Pointer<ENGINE>,
          )
        >('webcrypto_EVP_PKEY_CTX_new');

    EVP_PKEY_CTX_set0_rsa_oaep_label = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_PKEY_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<ffi.Uint8>, int)
        >('webcrypto_EVP_PKEY_CTX_set0_rsa_oaep_label');

    EVP_PKEY_CTX_set_rsa_mgf1_md = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>),
          int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>)
        >('webcrypto_EVP_PKEY_CTX_set_rsa_mgf1_md');

    EVP_PKEY_CTX_set_rsa_oaep_md = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>),
          int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>)
        >('webcrypto_EVP_PKEY_CTX_set_rsa_oaep_md');

    EVP_PKEY_CTX_set_rsa_padding = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Int),
          int Function(ffi.Pointer<EVP_PKEY_CTX>, int)
        >('webcrypto_EVP_PKEY_CTX_set_rsa_padding');

    EVP_PKEY_CTX_set_rsa_pss_saltlen = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Int),
          int Function(ffi.Pointer<EVP_PKEY_CTX>, int)
        >('webcrypto_EVP_PKEY_CTX_set_rsa_pss_saltlen');

    EVP_PKEY_decrypt = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_PKEY_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(
            ffi.Pointer<EVP_PKEY_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_PKEY_decrypt');

    EVP_PKEY_decrypt_init = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>),
          int Function(ffi.Pointer<EVP_PKEY_CTX>)
        >('webcrypto_EVP_PKEY_decrypt_init');

    EVP_PKEY_encrypt = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<EVP_PKEY_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(
            ffi.Pointer<EVP_PKEY_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.Size>,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_EVP_PKEY_encrypt');

    EVP_PKEY_encrypt_init = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY_CTX>),
          int Function(ffi.Pointer<EVP_PKEY_CTX>)
        >('webcrypto_EVP_PKEY_encrypt_init');

    EVP_PKEY_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<EVP_PKEY>),
          void Function(ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_PKEY_free');

    EVP_PKEY_get1_EC_KEY = _lib
        .lookupFunction<
          ffi.Pointer<EC_KEY> Function(ffi.Pointer<EVP_PKEY>),
          ffi.Pointer<EC_KEY> Function(ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_PKEY_get1_EC_KEY');

    EVP_PKEY_get1_RSA = _lib
        .lookupFunction<
          ffi.Pointer<RSA> Function(ffi.Pointer<EVP_PKEY>),
          ffi.Pointer<RSA> Function(ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_PKEY_get1_RSA');

    EVP_PKEY_id = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY>),
          int Function(ffi.Pointer<EVP_PKEY>)
        >('webcrypto_EVP_PKEY_id');

    EVP_PKEY_new = _lib
        .lookupFunction<
          ffi.Pointer<EVP_PKEY> Function(),
          ffi.Pointer<EVP_PKEY> Function()
        >('webcrypto_EVP_PKEY_new');

    EVP_PKEY_set1_EC_KEY = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<EC_KEY>),
          int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<EC_KEY>)
        >('webcrypto_EVP_PKEY_set1_EC_KEY');

    EVP_PKEY_set1_RSA = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<RSA>),
          int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<RSA>)
        >('webcrypto_EVP_PKEY_set1_RSA');

    EVP_PKEY_set_type = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<EVP_PKEY>, ffi.Int),
          int Function(ffi.Pointer<EVP_PKEY>, int)
        >('webcrypto_EVP_PKEY_set_type');

    // ── HKDF ─────────────────────────────────────────────────────────────────
    HKDF = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
          )
        >('webcrypto_HKDF');

    // ── HMAC ─────────────────────────────────────────────────────────────────
    HMAC_CTX_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<HMAC_CTX>),
          void Function(ffi.Pointer<HMAC_CTX>)
        >('webcrypto_HMAC_CTX_free');

    HMAC_CTX_new = _lib
        .lookupFunction<
          ffi.Pointer<HMAC_CTX> Function(),
          ffi.Pointer<HMAC_CTX> Function()
        >('webcrypto_HMAC_CTX_new');

    HMAC_Final = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<HMAC_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.UnsignedInt>,
          ),
          int Function(
            ffi.Pointer<HMAC_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Pointer<ffi.UnsignedInt>,
          )
        >('webcrypto_HMAC_Final');

    HMAC_Init_ex = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<HMAC_CTX>,
            ffi.Pointer<ffi.Void>,
            ffi.Size,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
          ),
          int Function(
            ffi.Pointer<HMAC_CTX>,
            ffi.Pointer<ffi.Void>,
            int,
            ffi.Pointer<EVP_MD>,
            ffi.Pointer<ENGINE>,
          )
        >('webcrypto_HMAC_Init_ex');

    HMAC_size = _lib
        .lookupFunction<
          ffi.Size Function(ffi.Pointer<HMAC_CTX>),
          int Function(ffi.Pointer<HMAC_CTX>)
        >('webcrypto_HMAC_size');

    HMAC_Update = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<HMAC_CTX>,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
          ),
          int Function(ffi.Pointer<HMAC_CTX>, ffi.Pointer<ffi.Uint8>, int)
        >('webcrypto_HMAC_Update');

    // ── OPENSSL ───────────────────────────────────────────────────────────────
    OPENSSL_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<ffi.Void>),
          void Function(ffi.Pointer<ffi.Void>)
        >('webcrypto_OPENSSL_free');

    OPENSSL_malloc = _lib
        .lookupFunction<
          ffi.Pointer<ffi.Void> Function(ffi.Size),
          ffi.Pointer<ffi.Void> Function(int)
        >('webcrypto_OPENSSL_malloc');

    OPENSSL_memdup = _lib
        .lookupFunction<
          ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, ffi.Size),
          ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, int)
        >('webcrypto_OPENSSL_memdup');

    // ── PBKDF2 ────────────────────────────────────────────────────────────────
    PKCS5_PBKDF2_HMAC = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<ffi.Char>,
            ffi.Int,
            ffi.Pointer<ffi.Uint8>,
            ffi.Size,
            ffi.UnsignedInt,
            ffi.Pointer<EVP_MD>,
            ffi.Size,
            ffi.Pointer<ffi.Uint8>,
          ),
          int Function(
            ffi.Pointer<ffi.Char>,
            int,
            ffi.Pointer<ffi.Uint8>,
            int,
            int,
            ffi.Pointer<EVP_MD>,
            int,
            ffi.Pointer<ffi.Uint8>,
          )
        >('webcrypto_PKCS5_PBKDF2_HMAC');

    // ── RAND ─────────────────────────────────────────────────────────────────
    RAND_bytes = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<ffi.Uint8>, ffi.Size),
          int Function(ffi.Pointer<ffi.Uint8>, int)
        >('webcrypto_RAND_bytes');

    // ── RSA ───────────────────────────────────────────────────────────────────
    RSA_check_key = _lib
        .lookupFunction<
          ffi.Int Function(ffi.Pointer<RSA>),
          int Function(ffi.Pointer<RSA>)
        >('webcrypto_RSA_check_key');

    RSA_free = _lib
        .lookupFunction<
          ffi.Void Function(ffi.Pointer<RSA>),
          void Function(ffi.Pointer<RSA>)
        >('webcrypto_RSA_free');

    RSA_generate_key_ex = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<RSA>,
            ffi.Int,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BN_GENCB>,
          ),
          int Function(
            ffi.Pointer<RSA>,
            int,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BN_GENCB>,
          )
        >('webcrypto_RSA_generate_key_ex');

    RSA_get0_crt_params = _lib
        .lookupFunction<
          ffi.Void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          ),
          void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          )
        >('webcrypto_RSA_get0_crt_params');

    RSA_get0_factors = _lib
        .lookupFunction<
          ffi.Void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          ),
          void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          )
        >('webcrypto_RSA_get0_factors');

    RSA_get0_key = _lib
        .lookupFunction<
          ffi.Void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          ),
          void Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
            ffi.Pointer<ffi.Pointer<BIGNUM>>,
          )
        >('webcrypto_RSA_get0_key');

    RSA_new = _lib
        .lookupFunction<
          ffi.Pointer<RSA> Function(),
          ffi.Pointer<RSA> Function()
        >('webcrypto_RSA_new');

    RSA_set0_crt_params = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_RSA_set0_crt_params');

    RSA_set0_factors = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_RSA_set0_factors');

    RSA_set0_key = _lib
        .lookupFunction<
          ffi.Int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          ),
          int Function(
            ffi.Pointer<RSA>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
            ffi.Pointer<BIGNUM>,
          )
        >('webcrypto_RSA_set0_key');

    RSAPublicKey_dup = _lib
        .lookupFunction<
          ffi.Pointer<RSA> Function(ffi.Pointer<RSA>),
          ffi.Pointer<RSA> Function(ffi.Pointer<RSA>)
        >('webcrypto_RSAPublicKey_dup');
  }

  // ── Function fields ───────────────────────────────────────────────────────

  late final int Function() webcrypto_get_CBB_size;

  // BIGNUM
  late final int Function(
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  BN_add;
  late final ffi.Pointer<BIGNUM> Function(
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<BIGNUM>,
  )
  BN_bin2bn;
  late final int Function(ffi.Pointer<ffi.Uint8>, int, ffi.Pointer<BIGNUM>)
  BN_bn2bin_padded;
  late final int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>) BN_cmp;
  late final void Function(ffi.Pointer<BIGNUM>) BN_free;
  late final int Function(ffi.Pointer<BIGNUM>, ffi.Pointer<BIGNUM>, int)
  BN_lshift;
  late final ffi.Pointer<BIGNUM> Function() BN_new;
  late final int Function(ffi.Pointer<BIGNUM>) BN_num_bytes;
  late final int Function(ffi.Pointer<BIGNUM>, int) BN_set_word;
  late final int Function(
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  BN_sub;
  late final ffi.Pointer<BIGNUM> Function() BN_value_one;

  // CBB
  late final void Function(ffi.Pointer<CBB>) CBB_cleanup;
  late final ffi.Pointer<ffi.Uint8> Function(ffi.Pointer<CBB>) CBB_data;
  late final int Function(ffi.Pointer<CBB>) CBB_flush;
  late final int Function(ffi.Pointer<CBB>, int) CBB_init;
  late final int Function(ffi.Pointer<CBB>) CBB_len;
  late final void Function(ffi.Pointer<CBB>) CBB_zero;

  // CRYPTO
  late final int Function(ffi.Pointer<ffi.Void>, ffi.Pointer<ffi.Void>, int)
  CRYPTO_memcmp;

  // ECDH
  late final int Function(
    ffi.Pointer<ffi.Void>,
    int,
    ffi.Pointer<EC_POINT>,
    ffi.Pointer<EC_KEY>,
    ffi.Pointer<
      ffi.NativeFunction<
        ffi.Pointer<ffi.Void> Function(
          ffi.Pointer<ffi.Void>,
          ffi.Size,
          ffi.Pointer<ffi.Void>,
          ffi.Pointer<ffi.Size>,
        )
      >
    >,
  )
  ECDH_compute_key;

  // ECDSA_SIG
  late final void Function(ffi.Pointer<ECDSA_SIG>) ECDSA_SIG_free;
  late final void Function(
    ffi.Pointer<ECDSA_SIG>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
  )
  ECDSA_SIG_get0;
  late final int Function(ffi.Pointer<CBB>, ffi.Pointer<ECDSA_SIG>)
  ECDSA_SIG_marshal;
  late final ffi.Pointer<ECDSA_SIG> Function() ECDSA_SIG_new;
  late final ffi.Pointer<ECDSA_SIG> Function(ffi.Pointer<CBS>) ECDSA_SIG_parse;

  // EC_GROUP
  late final void Function(ffi.Pointer<EC_GROUP>) EC_GROUP_free;
  late final ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_GROUP>)
  EC_GROUP_get0_order;
  late final int Function(ffi.Pointer<EC_GROUP>) EC_GROUP_get_curve_name;
  late final int Function(ffi.Pointer<EC_GROUP>) EC_GROUP_get_degree;
  late final ffi.Pointer<EC_GROUP> Function(int) EC_GROUP_new_by_curve_name;

  // EC_KEY
  late final int Function(ffi.Pointer<EC_KEY>) EC_KEY_check_key;
  late final void Function(ffi.Pointer<EC_KEY>) EC_KEY_free;
  late final int Function(ffi.Pointer<EC_KEY>) EC_KEY_generate_key;
  late final ffi.Pointer<EC_GROUP> Function(ffi.Pointer<EC_KEY>)
  EC_KEY_get0_group;
  late final ffi.Pointer<BIGNUM> Function(ffi.Pointer<EC_KEY>)
  EC_KEY_get0_private_key;
  late final ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_KEY>)
  EC_KEY_get0_public_key;
  late final int Function(ffi.Pointer<EC_KEY>) EC_KEY_get_enc_flags;
  late final ffi.Pointer<EC_KEY> Function(int) EC_KEY_new_by_curve_name;
  late final void Function(ffi.Pointer<EC_KEY>, int) EC_KEY_set_enc_flags;
  late final int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<BIGNUM>)
  EC_KEY_set_private_key;
  late final int Function(ffi.Pointer<EC_KEY>, ffi.Pointer<EC_POINT>)
  EC_KEY_set_public_key;
  late final int Function(
    ffi.Pointer<EC_KEY>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  EC_KEY_set_public_key_affine_coordinates;

  // EC_POINT
  late final void Function(ffi.Pointer<EC_POINT>) EC_POINT_free;
  late final int Function(
    ffi.Pointer<EC_GROUP>,
    ffi.Pointer<EC_POINT>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BN_CTX>,
  )
  EC_POINT_get_affine_coordinates_GFp;
  late final ffi.Pointer<EC_POINT> Function(ffi.Pointer<EC_GROUP>) EC_POINT_new;
  late final int Function(
    ffi.Pointer<EC_GROUP>,
    ffi.Pointer<EC_POINT>,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<BN_CTX>,
  )
  EC_POINT_oct2point;
  late final int Function(
    ffi.Pointer<CBB>,
    ffi.Pointer<EC_GROUP>,
    ffi.Pointer<EC_POINT>,
    int,
    ffi.Pointer<BN_CTX>,
  )
  EC_POINT_point2cbb;

  // ERR
  late final void Function() ERR_clear_error;
  late final ffi.Pointer<ffi.Char> Function(int, ffi.Pointer<ffi.Char>, int)
  ERR_error_string_n;
  late final int Function() ERR_get_error;
  late final int Function() ERR_peek_error;

  // EVP_AEAD
  late final ffi.Pointer<EVP_AEAD> Function() EVP_aead_aes_128_gcm;
  late final ffi.Pointer<EVP_AEAD> Function() EVP_aead_aes_256_gcm;
  late final void Function(ffi.Pointer<EVP_AEAD_CTX>) EVP_AEAD_CTX_free;
  late final ffi.Pointer<EVP_AEAD_CTX> Function(
    ffi.Pointer<EVP_AEAD>,
    ffi.Pointer<ffi.Uint8>,
    int,
    int,
  )
  EVP_AEAD_CTX_new;
  late final int Function(
    ffi.Pointer<EVP_AEAD_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Size>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_AEAD_CTX_open;
  late final int Function(
    ffi.Pointer<EVP_AEAD_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Size>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_AEAD_CTX_seal;
  late final int Function(ffi.Pointer<EVP_AEAD>) EVP_AEAD_key_length;
  late final int Function(ffi.Pointer<EVP_AEAD>) EVP_AEAD_max_overhead;
  late final int Function(ffi.Pointer<EVP_AEAD>) EVP_AEAD_max_tag_len;
  late final int Function(ffi.Pointer<EVP_AEAD>) EVP_AEAD_nonce_length;

  // EVP_CIPHER
  late final ffi.Pointer<EVP_CIPHER> Function() EVP_aes_128_cbc;
  late final ffi.Pointer<EVP_CIPHER> Function() EVP_aes_128_ctr;
  late final ffi.Pointer<EVP_CIPHER> Function() EVP_aes_256_cbc;
  late final ffi.Pointer<EVP_CIPHER> Function() EVP_aes_256_ctr;
  late final int Function(ffi.Pointer<EVP_CIPHER>) EVP_CIPHER_block_size;
  late final void Function(ffi.Pointer<EVP_CIPHER_CTX>) EVP_CIPHER_CTX_free;
  late final ffi.Pointer<EVP_CIPHER_CTX> Function() EVP_CIPHER_CTX_new;
  late final int Function(
    ffi.Pointer<EVP_CIPHER_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int>,
  )
  EVP_CipherFinal_ex;
  late final int Function(
    ffi.Pointer<EVP_CIPHER_CTX>,
    ffi.Pointer<EVP_CIPHER>,
    ffi.Pointer<ENGINE>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_CipherInit_ex;
  late final int Function(ffi.Pointer<EVP_CIPHER>) EVP_CIPHER_iv_length;
  late final int Function(
    ffi.Pointer<EVP_CIPHER_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Int>,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_CipherUpdate;

  // EVP_MD
  late final ffi.Pointer<EVP_MD> Function() EVP_sha1;
  late final ffi.Pointer<EVP_MD> Function() EVP_sha256;
  late final ffi.Pointer<EVP_MD> Function() EVP_sha384;
  late final ffi.Pointer<EVP_MD> Function() EVP_sha512;
  late final int Function(
    ffi.Pointer<EVP_MD_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Uint32>,
  )
  EVP_DigestFinal;
  late final int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<EVP_MD>)
  EVP_DigestInit;
  late final int Function(
    ffi.Pointer<EVP_MD_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Size>,
  )
  EVP_DigestSignFinal;
  late final int Function(
    ffi.Pointer<EVP_MD_CTX>,
    ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
    ffi.Pointer<EVP_MD>,
    ffi.Pointer<ENGINE>,
    ffi.Pointer<EVP_PKEY>,
  )
  EVP_DigestSignInit;
  late final int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
  EVP_DigestSignUpdate;
  late final int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
  EVP_DigestUpdate;
  late final int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Uint8>, int)
  EVP_DigestVerifyFinal;
  late final int Function(
    ffi.Pointer<EVP_MD_CTX>,
    ffi.Pointer<ffi.Pointer<EVP_PKEY_CTX>>,
    ffi.Pointer<EVP_MD>,
    ffi.Pointer<ENGINE>,
    ffi.Pointer<EVP_PKEY>,
  )
  EVP_DigestVerifyInit;
  late final int Function(ffi.Pointer<EVP_MD_CTX>, ffi.Pointer<ffi.Void>, int)
  EVP_DigestVerifyUpdate;
  late final void Function(ffi.Pointer<EVP_MD_CTX>) EVP_MD_CTX_free;
  late final ffi.Pointer<EVP_MD_CTX> Function() EVP_MD_CTX_new;
  late final int Function(ffi.Pointer<EVP_MD_CTX>) EVP_MD_CTX_size;
  late final int Function(ffi.Pointer<EVP_MD>) EVP_MD_size;

  // EVP_PKEY
  late final int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>)
  EVP_marshal_private_key;
  late final int Function(ffi.Pointer<CBB>, ffi.Pointer<EVP_PKEY>)
  EVP_marshal_public_key;
  late final ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>)
  EVP_parse_private_key;
  late final ffi.Pointer<EVP_PKEY> Function(ffi.Pointer<CBS>)
  EVP_parse_public_key;
  late final void Function(ffi.Pointer<EVP_PKEY_CTX>) EVP_PKEY_CTX_free;
  late final ffi.Pointer<EVP_PKEY_CTX> Function(
    ffi.Pointer<EVP_PKEY>,
    ffi.Pointer<ENGINE>,
  )
  EVP_PKEY_CTX_new;
  late final int Function(
    ffi.Pointer<EVP_PKEY_CTX>,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_PKEY_CTX_set0_rsa_oaep_label;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>)
  EVP_PKEY_CTX_set_rsa_mgf1_md;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>, ffi.Pointer<EVP_MD>)
  EVP_PKEY_CTX_set_rsa_oaep_md;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>, int)
  EVP_PKEY_CTX_set_rsa_padding;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>, int)
  EVP_PKEY_CTX_set_rsa_pss_saltlen;
  late final int Function(
    ffi.Pointer<EVP_PKEY_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Size>,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_PKEY_decrypt;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>) EVP_PKEY_decrypt_init;
  late final int Function(
    ffi.Pointer<EVP_PKEY_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.Size>,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  EVP_PKEY_encrypt;
  late final int Function(ffi.Pointer<EVP_PKEY_CTX>) EVP_PKEY_encrypt_init;
  late final void Function(ffi.Pointer<EVP_PKEY>) EVP_PKEY_free;
  late final ffi.Pointer<EC_KEY> Function(ffi.Pointer<EVP_PKEY>)
  EVP_PKEY_get1_EC_KEY;
  late final ffi.Pointer<RSA> Function(ffi.Pointer<EVP_PKEY>) EVP_PKEY_get1_RSA;
  late final int Function(ffi.Pointer<EVP_PKEY>) EVP_PKEY_id;
  late final ffi.Pointer<EVP_PKEY> Function() EVP_PKEY_new;
  late final int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<EC_KEY>)
  EVP_PKEY_set1_EC_KEY;
  late final int Function(ffi.Pointer<EVP_PKEY>, ffi.Pointer<RSA>)
  EVP_PKEY_set1_RSA;
  late final int Function(ffi.Pointer<EVP_PKEY>, int) EVP_PKEY_set_type;

  // HKDF
  late final int Function(
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<EVP_MD>,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
  )
  HKDF;

  // HMAC
  late final void Function(ffi.Pointer<HMAC_CTX>) HMAC_CTX_free;
  late final ffi.Pointer<HMAC_CTX> Function() HMAC_CTX_new;
  late final int Function(
    ffi.Pointer<HMAC_CTX>,
    ffi.Pointer<ffi.Uint8>,
    ffi.Pointer<ffi.UnsignedInt>,
  )
  HMAC_Final;
  late final int Function(
    ffi.Pointer<HMAC_CTX>,
    ffi.Pointer<ffi.Void>,
    int,
    ffi.Pointer<EVP_MD>,
    ffi.Pointer<ENGINE>,
  )
  HMAC_Init_ex;
  late final int Function(ffi.Pointer<HMAC_CTX>) HMAC_size;
  late final int Function(ffi.Pointer<HMAC_CTX>, ffi.Pointer<ffi.Uint8>, int)
  HMAC_Update;

  // OPENSSL
  late final void Function(ffi.Pointer<ffi.Void>) OPENSSL_free;
  late final ffi.Pointer<ffi.Void> Function(int) OPENSSL_malloc;
  late final ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>, int)
  OPENSSL_memdup;

  // PBKDF2
  late final int Function(
    ffi.Pointer<ffi.Char>,
    int,
    ffi.Pointer<ffi.Uint8>,
    int,
    int,
    ffi.Pointer<EVP_MD>,
    int,
    ffi.Pointer<ffi.Uint8>,
  )
  PKCS5_PBKDF2_HMAC;

  // RAND
  late final int Function(ffi.Pointer<ffi.Uint8>, int) RAND_bytes;

  // RSA
  late final int Function(ffi.Pointer<RSA>) RSA_check_key;
  late final void Function(ffi.Pointer<RSA>) RSA_free;
  late final int Function(
    ffi.Pointer<RSA>,
    int,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BN_GENCB>,
  )
  RSA_generate_key_ex;
  late final void Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
  )
  RSA_get0_crt_params;
  late final void Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
  )
  RSA_get0_factors;
  late final void Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
    ffi.Pointer<ffi.Pointer<BIGNUM>>,
  )
  RSA_get0_key;
  late final ffi.Pointer<RSA> Function() RSA_new;
  late final int Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  RSA_set0_crt_params;
  late final int Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  RSA_set0_factors;
  late final int Function(
    ffi.Pointer<RSA>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
    ffi.Pointer<BIGNUM>,
  )
  RSA_set0_key;
  late final ffi.Pointer<RSA> Function(ffi.Pointer<RSA>) RSAPublicKey_dup;
}
