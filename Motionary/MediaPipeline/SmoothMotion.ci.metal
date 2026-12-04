#include <CoreImage/CoreImage.h>

using namespace metal;

extern "C" float4 smoothMotion(
    coreimage::sampler first,
    coreimage::sampler second,
    coreimage::sampler forward,
    coreimage::sampler backward,
    float2 scale,
    float t,
    coreimage::destination destination
) {
    float2 p = destination.coord();
    float2 f = forward.sample(forward.transform(p)).rg * scale;
    float2 b = backward.sample(backward.transform(p)).rg * scale;
    float2 aPoint = p - f * t;
    float2 bPoint = p - b * (1.0f - t);
    f = forward.sample(forward.transform(aPoint)).rg;
    b = backward.sample(backward.transform(bPoint)).rg;
    aPoint = p - f * scale * t;
    bPoint = p - b * scale * (1.0f - t);
    float4 a = first.sample(first.transform(aPoint));
    float4 c = second.sample(second.transform(bPoint));
    float2 reverseF = backward.sample(backward.transform(aPoint + f * scale)).rg;
    float2 reverseB = forward.sample(forward.transform(bPoint + b * scale)).rg;
    float confidenceA = 1.0f - smoothstep(1.5f, 4.0f + 0.15f * length(f), length(f + reverseF));
    float confidenceB = 1.0f - smoothstep(1.5f, 4.0f + 0.15f * length(b), length(b + reverseB));
    float wa = (1.0f - t) * confidenceA;
    float wb = t * confidenceB;
    if (wa + wb < 0.15f) {
        return t < 0.5f ? first.sample(first.transform(p)) : second.sample(second.transform(p));
    }
    return (a * wa + c * wb) / (wa + wb);
}
