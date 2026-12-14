// SPDX-License-Identifier: Apache-2.0
#pragma once
#include <stdbool.h>
bool fv_begin(void);
void fv_open(int width, int height, const unsigned char *title);
void fv_activate(void);
void fv_row(int index, const unsigned char *heading, const unsigned char *label,
            float x, float y, float width, float height, const unsigned char *fill,
            const unsigned char *border, int thickness);
void fv_draw(const unsigned char *message);
int fv_next(float *x, float *y);
bool fv_check(int index, const unsigned char *color);
void fv_close(void);
