// SPDX-License-Identifier: Apache-2.0
#pragma once
#include <stdint.h>
#include <stdbool.h>
bool af_fonts(void);
uint64_t af_window(bool hidden);
void af_close(uint64_t window);
void af_release(uint64_t object);
uint64_t af_string(const unsigned char *utf8);
uint64_t af_web(uint64_t html);
uint64_t af_text(uint64_t text);
uint64_t af_attach(uint64_t window, uint64_t web);
double af_width(uint64_t window);
double af_height(uint64_t window);
bool af_flipped(uint64_t window);
void af_add(uint64_t window, uint64_t field, double x, double y, double width, double height, uint64_t mask);
bool af_focus(uint64_t window, uint64_t view);
uint64_t af_responder(uint64_t window);
bool af_inside(uint64_t responder, uint64_t view);
void af_label(uint64_t window, const unsigned char *text);
void af_activate(uint64_t window, bool force);
bool af_wait(uint64_t window, int milliseconds, bool hidden);
