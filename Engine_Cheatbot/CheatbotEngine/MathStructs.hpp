#pragma once
#include <cmath>



struct FVector {
    float X = 0, Y = 0, Z = 0;
    FVector() = default;
    FVector(float x, float y, float z) : X(x), Y(y), Z(z) {}
    FVector operator+(const FVector& o) const { return {X+o.X, Y+o.Y, Z+o.Z}; }
    FVector operator-(const FVector& o) const { return {X-o.X, Y-o.Y, Z-o.Z}; }
    FVector operator*(float s) const { return {X*s, Y*s, Z*s}; }
    float Dot(const FVector& o) const { return X*o.X + Y*o.Y + Z*o.Z; }
    float Length() const { return sqrtf(X*X + Y*Y + Z*Z); }
    FVector Normalized() const { float l = Length(); return l > 0 ? FVector{X/l, Y/l, Z/l} : FVector{}; }
};

struct FVector2D {
    float X = 0, Y = 0;
    FVector2D() = default;
    FVector2D(float x, float y) : X(x), Y(y) {}
    float Distance(const FVector2D& o) const { float dx=X-o.X, dy=Y-o.Y; return sqrtf(dx*dx+dy*dy); }
};

struct FRotator {
    float Pitch = 0, Yaw = 0, Roll = 0;
    FRotator() = default;
    FRotator(float p, float y, float r) : Pitch(p), Yaw(y), Roll(r) {}
};

struct FQuat {
    float X = 0, Y = 0, Z = 0, W = 1;
};

struct FLinearColor {
    float R = 0, G = 0, B = 0, A = 1;
};

struct FMatrix {
    float _11,_12,_13,_14;
    float _21,_22,_23,_24;
    float _31,_32,_33,_34;
    float _41,_42,_43,_44;
};

// math helpers (aimbot ke liye)
static inline FRotator ToRotator(const FVector& from, const FVector& to) {
    FVector d = to - from;
    FRotator r;
    r.Pitch = atan2f(d.Z, sqrtf(d.X*d.X + d.Y*d.Y)) * (180.0f / 3.14159265f);
    r.Yaw   = atan2f(d.Y, d.X) * (180.0f / 3.14159265f);
    r.Roll  = 0;
    return r;
}

static inline FVector RotatorToVector(const FRotator& r) {
    float rad = 3.14159265f / 180.0f;
    float sp = sinf(r.Pitch * rad), cp = cosf(r.Pitch * rad);
    float sy = sinf(r.Yaw * rad), cy = cosf(r.Yaw * rad);
    return FVector{ cp * cy, cp * sy, sp };
}

// ─── POV / CameraCache structs (aimbot ke liye) ───
struct FMinimalViewInfo {
    FVector  Location;              // 0x0  (0xc)
    FVector  LocationLocalSpace;    // 0xc  (0xc)
    FRotator Rotation;              // 0x18 (0xc)
    float    FOV;                   // 0x24 (0x4)
    // baaki fields (0x5b0 total) — abhi use nahi
};

struct FCameraCacheEntry {
    float            TimeStamp;     // 0x0  (0x4)
    unsigned char    Unknown[0xc];  // 0x4..0x10
    FMinimalViewInfo POV;           // 0x10 (0x5b0)
};
