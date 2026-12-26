#pragma once
#include <cmath>
#include <cstdint>
#include <string>
#include <codecvt>
#include <locale>
#include <unordered_set>
#include <cstring>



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

/*
struct FLinearColor {
    float R = 0, G = 0, B = 0, A = 1;

    FLinearColor() = default;

    FLinearColor(float r, float g, float b, float a)
        : R(r), G(g), B(b), A(a) {}
};*/

struct FLinearColor {
    float R;
    float G;
    float B;
    float A;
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

/*
template<class T>
struct TArray
{
    friend struct FString;

public:
    inline TArray()
    {
        Data = nullptr;
        Count = Max = 0;
    };

    inline int Num() const
    {
        return Count;
    };

    inline T& operator[](int i)
    {
        return Data[i];
    };

    inline const T& operator[](int i) const
    {
        return Data[i];
    };

    inline bool IsValidIndex(int i) const
    {
        return i < Num();
    }

    inline bool IsValid() const
    {
        return Data != nullptr && Count > 0;
    }

    inline T* begin()
    {
        return Data;
    }

    inline T* end()
    {
        return Data + Count;
    }

    inline const T* begin() const
    {
        return Data;
    }

    inline const T* end() const
    {
        return Data + Count;
    }

    void Add(const T& element)
    {
        if (Count >= Max)
        {
            int newMax = Max == 0 ? 4 : Max * 2;
            T* newData = new T[newMax];

            if (Data)
            {
                for (int i = 0; i < Count; i++)
                    newData[i] = Data[i];

                delete[] Data;
            }

            Data = newData;
            Max = newMax;
        }

        Data[Count++] = element;
    }

    void RemoveAt(int index)
    {
        if (!IsValidIndex(index))
            return;

        for (int i = index; i < Count - 1; i++)
            Data[i] = Data[i + 1];

        Count--;
    }

    void Reset()
    {
        if (Data)
        {
            for (int i = 0; i < Count; ++i)
            {
                Data[i].~T();
            }

            operator delete[](Data);
            Data = nullptr;
        }

        Count = 0;
        Max = 0;
    }

    template <typename... Args>
    void EmplaceBack(Args&&... args)
    {
        if (Count >= Max)
        {
            int newMax = Max == 0 ? 4 : Max * 2;
            T* newData = (T*)::operator new(sizeof(T) * newMax);

            for (int i = 0; i < Count; i++)
            {
                new (&newData[i]) T(std::move(Data[i]));
                Data[i].~T();
            }

            ::operator delete(Data);

            Data = newData;
            Max = newMax;
        }

        new (&Data[Count]) T(std::forward<Args>(args)...);
        Count++;
    }

private:
    T* Data;
    int32_t Count;
    int32_t Max;
};


#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"

struct FString : private TArray<unsigned short>
{
    inline FString()
    {
    }

    static FString FromRawUTF16(unsigned short* data, int length)
    {
        FString result;
        result.Data = data;
        result.Count = result.Max = length > 0 ? length + 1 : 0;
        return result;
    }

    FString(const std::wstring s)
    {
        Max = Count = !s.empty()
            ? static_cast<int32_t>((s.length() * 2) + 1)
            : 0;

        if (Count)
        {
            Data = (unsigned short*)(s.data());
        }
    }

    FString(const wchar_t* s)
        : FString(std::wstring(s))
    {
    }

    FString(const wchar_t* s, int len)
        : FString(std::wstring(s, s + len))
    {
    }

    FString(const std::string s)
    {
        std::wstring_convert<
            std::codecvt_utf8_utf16<wchar_t>
        > converter;

        std::wstring ws = converter.from_bytes(s);

        Max = Count = !ws.empty()
            ? static_cast<int32_t>((ws.length() * 2) + 1)
            : 0;

        if (Count)
        {
            Data = (unsigned short*)(ws.data());
        }
    }

    FString(const char* s)
        : FString(std::string(s))
    {
    }

    FString(const char* s, int len)
        : FString(std::string(s, s + len))
    {
    }

    inline bool IsValid() const
    {
        return Data != nullptr;
    }

    inline const wchar_t* ToWString() const
    {
        wchar_t* output = new wchar_t[Count + 1];

        for (int i = 0; i < Count; i++)
        {
            const char16_t uc = Data[i];

            if (uc - 0xd800u >= 2048u)
            {
                output[i] = uc;
            }
            else
            {
                if ((uc & 0xfffffc00) == 0xd800 &&
                    (uc & 0xfffffc00) == 0xdc00)
                {
                    output[i] =
                        (uc << 10) + Data[i] - 0x35fdc00;
                }
                else
                {
                    output[i] = L'?';
                }
            }
        }

        output[Count] = 0;
        return output;
    }

    inline const char* ToString() const
    {
        thread_local std::string result;
        result.clear();

        for (int i = 0; i < Count; ++i)
        {
            uint32_t codePoint = Data[i];

            if (codePoint >= 0xD800 &&
                codePoint <= 0xDBFF &&
                i + 1 < Count)
            {
                const uint32_t low = Data[i + 1];

                if (low >= 0xDC00 && low <= 0xDFFF)
                {
                    codePoint = 0x10000 +
                        ((codePoint - 0xD800) << 10) +
                        (low - 0xDC00);

                    ++i;
                }
            }

            if (codePoint <= 0x7F)
            {
                result.push_back(static_cast<char>(codePoint));
            }
            else if (codePoint <= 0x7FF)
            {
                result.push_back(
                    static_cast<char>(0xC0 | (codePoint >> 6))
                );

                result.push_back(
                    static_cast<char>(0x80 | (codePoint & 0x3F))
                );
            }
            else if (codePoint <= 0xFFFF)
            {
                result.push_back(
                    static_cast<char>(0xE0 | (codePoint >> 12))
                );

                result.push_back(
                    static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F))
                );

                result.push_back(
                    static_cast<char>(0x80 | (codePoint & 0x3F))
                );
            }
            else
            {
                result.push_back(
                    static_cast<char>(0xF0 | (codePoint >> 18))
                );

                result.push_back(
                    static_cast<char>(0x80 | ((codePoint >> 12) & 0x3F))
                );

                result.push_back(
                    static_cast<char>(0x80 | ((codePoint >> 6) & 0x3F))
                );

                result.push_back(
                    static_cast<char>(0x80 | (codePoint & 0x3F))
                );
            }
        }

        return result.c_str();
    }

    unsigned short* GetData() const
    {
        return Data;
    }

    int GetLength() const
    {
        return Count;
    }
};

#pragma clang diagnostic pop
*/

template<typename T>
struct TArray {
    struct FString;
    
    T* Data;
    int32_t Count;
    int32_t Max;
    
    T &operator[](int idx) {
        return Data[idx];
    }

    T &operator[](int idx) const {
        return Data[idx];
    }
     
  
};



struct FString : private TArray<unsigned short>
{
    FString()
    {
    }

    FString(const std::wstring s)
    {
        Max = Count = !s.empty() ? (s.length() * 2) + 1 : 0;
        if (Count)
        {
            Data = (unsigned short *)(s.data());
        }
    }

    FString(const wchar_t *s) : FString(std::wstring(s)) {
    }

    FString(const wchar_t *s, int len) : FString(std::wstring(s, s + len)) {
    }

    FString(const std::string s) {
        std::wstring_convert<std::codecvt_utf8_utf16<wchar_t>> converter;
        std::wstring ws = converter.from_bytes(s);

        Max = Count = !ws.empty() ? (ws.length() * 2) + 1 : 0;
        if (Count)
        {
            Data = (unsigned short *)(ws.data());
        }
    }

    FString(const char *s) : FString(std::string(s)) {
    }

    FString(const char *s, int len) : FString(std::string(s, s + len)) {
    }

    bool IsValid() const
    {
        return Data != nullptr;
    }

    const wchar_t* ToWString() const
    {
        wchar_t *output = new wchar_t[Count + 1];

        for (int i = 0; i < Count; i++) {
            const char16_t uc = Data[i];
            if (uc - 0xd800u >= 2048u) {
                output[i] = uc;
            } else {
                if ((uc & 0xfffffc00) == 0xd800 && (uc & 0xfffffc00) == 0xdc00)
                    output[i] = (uc << 10) + Data[i] - 0x35fdc00;
                else
                    output[i] = L'?';
            }
        }

        output[Count] = 0;
        return output;
    }

   const char* ToString() const
    {
        std::wstring_convert<std::codecvt_utf8_utf16<char16_t>,char16_t> convert;
        return convert.to_bytes(std::u16string(Data, Data + Count)).c_str();
    }
};

static const char* GetVehicleName(uint8_t type) {
    switch (type) {
        case 1:  return "Motorcycle";
        case 2:  return "Sidecar Motorcycle";
        case 3:  return "Dacia";
        case 4:  return "Mini Bus";
        case 5:  return "Pickup (Open Top)";
        case 6:  return "Pickup (Closed Top)";
        case 7:  return "Buggy";
        case 8:  return "UAZ";
        case 9:  return "UAZ (Closed Top)";
        case 10: return "UAZ (Open Top)";
        case 11: return "PG-117";
        case 12: return "Jet Ski";
        case 14: return "Mirado (Closed Top)";
        case 15: return "Mirado (Open Top)";
        case 16: return "Rony";
        case 17: return "Scooter";
        case 18: return "Snowmobile";
        case 19: return "Tukshai";
        case 20: return "Snowbike";
        case 23: return "Helicopter UH-60";
        case 33: return "Mirado (Gold)";
        case 35: return "Armed Dacia";
        case 36: return "Armed Pickup";
        case 37: return "Armed Buggy";
        case 38: return "Armed UAZ";
        case 39: return "Armed Helicopter UH-60";
        case 60: return "Motor Glider";
        case 24: return "BRDM";
        case 53: return "Monster Truck";
        case 61: return "Coupe RB";
        case 51: return "Zima UAZ";
        case 65: return "Mountain Bike";
    }
    return "Vehicle";
}
