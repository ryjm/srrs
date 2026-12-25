// Derived from `expf` in rust-lang/libm (libm/src/math/expf.rs), the
// routine `f32::exp` compiles to for WebAssembly. libm is available for use
// under the MIT license:
//
//   Permission is hereby granted, free of charge, to any person obtaining a
//   copy of this software and associated documentation files (the
//   "Software"), to deal in the Software without restriction, including
//   without limitation the rights to use, copy, modify, merge, publish,
//   distribute, sublicense, and/or sell copies of the Software, and to
//   permit persons to whom the Software is furnished to do so, subject to
//   the following conditions:
//
//   The above copyright notice and this permission notice shall be included
//   in all copies or substantial portions of the Software.
//
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//   OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
//   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
//   IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
//   CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
//   TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
//   SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
//
// That file carries this notice:
//
//   origin: FreeBSD /usr/src/lib/msun/src/e_expf.c
//
//   Conversion to float by Ian Lance Taylor, Cygnus Support, ian@cygnus.com.
//
//   ====================================================
//   Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
//   Developed at SunPro, a Sun Microsystems, Inc. business.
//   Permission to use, copy, modify, and distribute this
//   software is freely granted, provided that this notice
//   is preserved.
//   ====================================================

//! `e^x` in `f32`, bit for bit what `f32::exp` returns in the WebAssembly
//! build. The model takes about four thousand exponentials per answer or
//! query, and `f32::exp` is one call into libm for each. `exp_in_place`
//! takes a slice of them: every input in the common range goes through
//! the same arithmetic with no branch, so the loop over the slice runs
//! several values to a vector, each lane computing what `exp` does.

// libm's constants, by their bits.
const LN2_HI: f32 = f32::from_bits(0x3f31_7200); // 6.9314575195e-01
const LN2_LO: f32 = f32::from_bits(0x35bf_be8e); // 1.4286067653e-06
const INV_LN2: f32 = f32::from_bits(0x3fb8_aa3b); // 1.4426950216e+00
// Domain [-0.34568, 0.34568], range ~[-4.278e-9, 4.447e-9]:
// |x*(exp(x)+1)/(exp(x)-1) - p(x)| < 2**-27.74
const P1: f32 = f32::from_bits(0x3e2a_aa8f); //  1.6666625440e-1
const P2: f32 = f32::from_bits(0xbb35_5215); // -2.7667332906e-3

/// The bits of 87.33655. From there up in magnitude, and for a NaN, `exp`
/// overflows, underflows, or scales its result in more than one step.
const EDGE: u32 = 0x42ae_ac50;

/// The bits of `|x|`.
fn magnitude(x: f32) -> u32 {
    x.to_bits() & 0x7fff_ffff
}

/// Replaces each value with its exponential.
pub(super) fn exp_in_place(values: &mut [f32]) {
    if values.iter().all(|value| magnitude(*value) < EDGE) {
        for value in values {
            *value = exp_below_edge(*value);
        }
    } else {
        for value in values {
            *value = exp(*value);
        }
    }
}

/// `exp` for a magnitude below `EDGE`, without a branch. The scale `k` is
/// then within -126..=126, so a single multiplication by `2^k` applies it;
/// with `k` zero that and the reduction multiply by one and subtract zero,
/// which leaves the values `exp` computes on its shorter path.
fn exp_below_edge(x: f32) -> f32 {
    let hx = magnitude(x);
    let negative = x.to_bits() >> 31 != 0;
    let rounded = (INV_LN2 * x + if negative { -0.5 } else { 0.5 }) as i32;
    let k = if hx > 0x3f85_1592 {
        rounded
    } else if hx > 0x3eb1_7218 {
        if negative { -1 } else { 1 }
    } else {
        0
    };
    let kf = k as f32;
    let hi = x - kf * LN2_HI;
    let lo = kf * LN2_LO;
    let reduced = hi - lo;
    let xx = reduced * reduced;
    let c = reduced - xx * (P1 + xx * P2);
    let y = 1. + (reduced * c / (2. - c) - lo + hi);
    let scaled = y * f32::from_bits(((0x7f + k) as u32) << 23);
    if hx > 0x3900_0000 {
        scaled
    } else {
        1. + x
    }
}

/// libm's `expf`, branch for branch.
fn exp(mut x: f32) -> f32 {
    let x1p127 = f32::from_bits(0x7f00_0000);
    let hx = magnitude(x);
    let sign = (x.to_bits() >> 31) as i32;
    let negative = sign != 0;

    if hx >= EDGE {
        if hx > 0x7f80_0000 {
            return x; // NaN
        }
        if hx >= 0x42b1_7218 && !negative {
            return x * x1p127; // overflow, from 88.722839
        }
        if negative && hx >= 0x42cf_f1b5 {
            return 0.; // underflow, from -103.972084
        }
    }

    // argument reduction
    let k: i32;
    let hi: f32;
    let lo: f32;
    if hx > 0x3eb1_7218 {
        // |x| > 0.5 ln2
        if hx > 0x3f85_1592 {
            // |x| > 1.5 ln2
            k = (INV_LN2 * x + if negative { -0.5 } else { 0.5 }) as i32;
        } else {
            k = 1 - sign - sign;
        }
        let kf = k as f32;
        hi = x - kf * LN2_HI; // k*ln2hi is exact here
        lo = kf * LN2_LO;
        x = hi - lo;
    } else if hx > 0x3900_0000 {
        // |x| > 2**-14
        k = 0;
        hi = x;
        lo = 0.;
    } else {
        return 1. + x;
    }

    // x is now in primary range
    let xx = x * x;
    let c = x - xx * (P1 + xx * P2);
    let y = 1. + (x * c / (2. - c) - lo + hi);
    if k == 0 {
        y
    } else {
        scale(y, k)
    }
}

/// `x * 2^n` as libm's `scalbnf` computes it: in one multiplication when
/// `2^n` is a normal number, and otherwise by steps that neither overflow
/// early nor round a subnormal result twice.
fn scale(mut x: f32, mut n: i32) -> f32 {
    let x1p127 = f32::from_bits(0x7f00_0000);
    // 2^-126 * 2^24: no finite product with it is subnormal
    let x1p_102 = f32::from_bits(0x0080_0000) * f32::from_bits(0x4b80_0000);
    if n > 127 {
        x *= x1p127;
        n -= 127;
        if n > 127 {
            x *= x1p127;
            n -= 127;
            if n > 127 {
                n = 127;
            }
        }
    } else if n < -126 {
        x *= x1p_102;
        n += 102;
        if n < -126 {
            x *= x1p_102;
            n += 102;
            if n < -126 {
                n = -126;
            }
        }
    }
    x * f32::from_bits(((0x7f + n) as u32) << 23)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Inputs on both sides of every branch of `exp`, each with the bits
    /// that `f32::exp` returns for it in the WebAssembly build.
    const LIBM: &[(u32, u32)] = &[
        (0x00000000, 0x3f800000), // 0 -> 1
        (0x80000000, 0x3f800000), // -0 -> 1
        (0x00000001, 0x3f800000), // 1.4e-45 -> 1
        (0x80000001, 0x3f800000), // -1.4e-45 -> 1
        (0x39000000, 0x3f800400), // 2^-14 -> 1.0001220703125
        (0x39000001, 0x3f800400),
        (0xb9000000, 0x3f7ff800), // -2^-14 -> 0.9998779296875
        (0xb9000001, 0x3f7ff800),
        (0x3eb17218, 0x3fb504f3), // 0.5 ln 2 -> 1.4142135
        (0x3eb17219, 0x3fb504f4),
        (0xbeb17218, 0x3f3504f3), // -0.5 ln 2 -> 0.70710677
        (0xbeb17219, 0x3f3504f3),
        (0x3f851592, 0x403504f3), // 1.5 ln 2 -> 2.828427
        (0x3f851593, 0x403504f4),
        (0xbf851592, 0x3eb504f3), // -1.5 ln 2 -> 0.35355338
        (0xbf851593, 0x3eb504f2),
        (0x3f000000, 0x3fd3094c), // 0.5 -> 1.6487212
        (0xbf000000, 0x3f1b4598), // -0.5 -> 0.60653067
        (0x3f800000, 0x402df854), // 1 -> 2.7182817
        (0xbf800000, 0x3ebc5ab2), // -1 -> 0.36787945
        (0x41200000, 0x46ac14ee), // 10 -> 22026.465
        (0xc1200000, 0x383e6bce), // -10 -> 4.539993e-5
        (0x41a00000, 0x4de75844), // 20 -> 485165180
        (0xc1a00000, 0x310da433), // -20 -> 2.0611537e-9
        (0x42480000, 0x638c881f), // 50 -> 5.1847055e21
        (0xc2480000, 0x1b692beb), // -50 -> 1.9287499e-22
        (0x42aeac4f, 0x7e7fffb4), // 87.33654 -> 8.5070206e37
        (0x42aeac50, 0x7e80001a), // 87.33655 -> 8.5070855e37
        (0xc2aeac4f, 0x00800026), // -87.33654 -> 1.1754997e-38
        (0xc2aeac50, 0x007fffe6), // -87.33655 -> 1.1754907e-38, subnormal
        (0x42b00000, 0x7ef882b7), // 88 -> 1.6516363e38
        (0x42b17217, 0x7f7fff84), // 88.72283 -> 3.4027985e38
        (0x42b17218, 0x7f800000), // 88.72284 -> infinity
        (0x42c80000, 0x7f800000), // 100 -> infinity
        (0xc2b00000, 0x0041edc4), // -88 -> 6.0546015e-39
        (0xc2b40000, 0x0008ec28), // -90 -> 8.194009e-40
        (0xc2be0000, 0x00000f64), // -95 -> 5.521116e-42
        (0xc2c80000, 0x0000001b), // -100 -> 3.7835e-44
        (0xc2ce0000, 0x00000001), // -103 -> 1.4e-45
        (0xc2cff1b4, 0x00000001), // -103.97208 -> 1.4e-45
        (0xc2cff1b5, 0x00000000), // -103.972084 -> 0
        (0xc2d00000, 0x00000000), // -104 -> 0
        (0xc47a0000, 0x00000000), // -1000 -> 0
        (0x7f800000, 0x7f800000), // infinity -> infinity
        (0xff800000, 0x00000000), // -infinity -> 0
        (0x7fc00000, 0x7fc00000), // NaN -> NaN
        (0xffc00000, 0xffc00000),
        (0x7f800001, 0x7f800001),
    ];

    #[test]
    fn exp_returns_the_bits_of_libm_on_each_branch() {
        for &(input, output) in LIBM {
            let got = exp(f32::from_bits(input)).to_bits();
            assert_eq!(got, output, "exp of bits {input:#010x}: {got:#010x}");
        }
    }

    /// Every input the branch-free path serves gives the bits `exp` gives:
    /// all of them in a release build, one in 61 in a debug build.
    #[test]
    fn the_path_without_a_branch_is_exp_bit_for_bit() {
        const PARTS: u32 = 8;
        let step = if cfg!(debug_assertions) { 61 } else { 1 };
        std::thread::scope(|scope| {
            for part in 0..PARTS {
                scope.spawn(move || {
                    for low in (0..u32::MAX / PARTS + 1).step_by(step) {
                        let bits = part * (u32::MAX / PARTS + 1) + low;
                        let x = f32::from_bits(bits);
                        if magnitude(x) >= EDGE {
                            continue;
                        }
                        let (got, want) = (exp_below_edge(x).to_bits(), exp(x).to_bits());
                        assert_eq!(got, want, "exp({x:e}), bits {bits:#010x}");
                    }
                });
            }
        });
    }

    /// A slice goes one way as a whole: `exp` for every value when any of
    /// them is at the edge or beyond it.
    #[test]
    fn a_slice_of_any_length_and_range_gets_exp_of_each_value() {
        let inputs: Vec<f32> = LIBM.iter().map(|&(input, _)| f32::from_bits(input)).collect();
        let common: Vec<f32> = (-340..340).map(|step| step as f32 * 0.257).collect();
        for values in [&inputs[..], &common[..]] {
            for length in [0, 1, 3, 4, 7, 16, 64, values.len()] {
                for chunk in values.chunks(length.max(1)) {
                    let mut got = chunk.to_vec();
                    exp_in_place(&mut got);
                    for (got, x) in got.iter().zip(chunk) {
                        assert_eq!(got.to_bits(), exp(*x).to_bits(), "exp({x:e})");
                    }
                }
            }
        }
    }
}
