#include <stdio.h>
#include <stdint.h>
#include <math.h>
#include <string.h>
#include "libavutil/tx.h"

static void write_floats(FILE *f, const float *v, int n) {
    for (int i = 0; i < n; i++)
        fprintf(f, "%.9g\n", v[i]);
}

static void run_case(FILE *f, enum AVTXType type, int len, int inverse,
                     int input_len, int output_len, float scale) {
    AVTXContext *ctx = NULL;
    av_tx_fn fn = NULL;
    float input[160], output[160], original[160];
    if (av_tx_init(&ctx, &fn, type, inverse, len, &scale, 0) < 0) {
        fprintf(stderr, "av_tx_init failed\n");
        return;
    }
    for (int v = 0; v < 32; v++) {
        for (int i = 0; i < input_len; i++) {
            input[i] = sinf((float)(i * 37 + v * 101) * 0.013f) *
                       cosf((float)(i * 11 - v * 17) * 0.021f) +
                       ((i * 29 + v * 7) % 23 - 11) * 0.001f;
        }
        memcpy(original, input, sizeof(input));
        write_floats(f, input, input_len);
        fn(ctx, output, input, inverse && type == AV_TX_FLOAT_RDFT ?
                                  sizeof(AVComplexFloat) : sizeof(float));
        write_floats(f, output, output_len);
        if (v == 0 && type == AV_TX_FLOAT_DCT_I) {
            double maxerr = 0;
            for (int k = 0; k < 64; k++) {
                double sum = original[0] + ((k & 1) ? -original[63] : original[63]);
                for (int n = 1; n < 63; n++)
                    sum += 2.0 * original[n] * cos(M_PI * k * n / 63.0);
                sum /= 64.0;
                maxerr = fmax(maxerr, fabs(sum - output[k]));
                if (k < 4) printf("dct k%d formula=%g avtx=%g\n", k, sum, output[k]);
            }
            printf("dct formula maxerr=%g\n", maxerr);
        }
        if (v == 0 && type == AV_TX_FLOAT_DST_I) {
            double standard[65];
            for (int k = 0; k <= 64; k++) {
                double sum = 0;
                for (int n = 0; n < 64; n++)
                    sum += 2.0 * original[n] * sin(M_PI * (n + 1) * (k + 1) / 130.0);
                standard[k] = sum / 64.0;
            }
            double tmp[130] = {0};
            for (int i = 1; i < 65; i++) {
                double a = original[i - 1];
                tmp[i] = -a;
                tmp[130 - i] = a;
            }
            double re65[65], im65[65], direct[130];
            for (int k = 0; k < 65; k++) {
                double sr = 0, si = 0;
                for (int j = 0; j < 65; j++) {
                    double angle = 2.0 * M_PI * k * j / 65.0;
                    double c = cos(angle), sn = sin(angle);
                    double a = tmp[2*j], b = tmp[2*j+1];
                    sr += a*c + b*sn;
                    si += b*c - a*sn;
                }
                re65[k]=sr; im65[k]=si;
            }
            double s = 1.0/64.0, f5=-0.5*s, f6=0.5*s, f7=-0.5*s;
            double tcos[33], tsin[33];
            for (int i=0;i<33;i++) {
                tcos[i]=cos(2.0*M_PI*i/130.0);
                tsin[i]=-cos(((130.0-i*4.0)/4.0)*2.0*M_PI/130.0);
            }
            double t0=f5*(im65[32]-im65[33]), t1=f6*(im65[32]+im65[33]);
            double t2=f7*(re65[32]-re65[33]);
            double t3=t1*tsin[32]+t2*tcos[32], mid=t0+t3;
            for (int i=1;i<=32;i++) {
                double a0=f5*(im65[i]-im65[65-i]), a1=f6*(im65[i]+im65[65-i]);
                double a2=f7*(re65[i]-re65[65-i]);
                double a3=a1*tsin[i]+a2*tcos[i];
                direct[i-1]=a3-a0;
                direct[129-i]=a0+a3;
            }
            for (int i=1;i<33;i++) direct[65-i]=direct[130-i];
            direct[32]=mid;
            for (int k = 0; k < 10; k++)
                printf("dst map k%d direct65=%g avtx=%g\n", k, direct[k], output[k]);
            for (int j = 0; j < 65; j++) {
                int best = -1; double besterr = 1e9;
                for (int k = 0; k <= 64; k++) {
                    double err = fabs(standard[k] - output[j]);
                    if (err < besterr) { besterr = err; best = k; }
                }
                printf("dst out%d=%g source%d=%g err=%g\n", j, output[j], best, standard[best], besterr);
            }
        }
    }
    av_tx_uninit(&ctx);
}

int main(void) {
    FILE *f = fopen("/s/tx_vectors.txt", "w");
    if (!f) return 1;
    run_case(f, AV_TX_FLOAT_RDFT, 128, 0, 128, 130, 1.0f);
    run_case(f, AV_TX_FLOAT_RDFT, 128, 1, 130, 128, 1.0f);
    run_case(f, AV_TX_FLOAT_DCT_I, 64, 0, 64, 64, 1.0f / 64.0f);
    run_case(f, AV_TX_FLOAT_DST_I, 64, 0, 64, 65, 1.0f / 64.0f);
    fclose(f);
    return 0;
}
