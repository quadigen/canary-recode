#include "jph_api.h"

#define ENABLE_VHACD_IMPLEMENTATION 1
#include "VHACD.h"

#include <Jolt/Jolt.h>
#include <Jolt/Physics/Collision/Shape/CompoundShape.h>
#include <Jolt/Physics/Collision/Shape/StaticCompoundShape.h>
#include <Jolt/Physics/Collision/Shape/ConvexHullShape.h>

#include <atomic>
#include <memory>
#include <cstdint>

namespace
{

JPH::Vec3 ToJPHVec3(const JPH_Vec3& v)
{
    return JPH::Vec3(v.x, v.y, v.z);
}

struct VHACDInterfaceDeleter
{
    void operator()(VHACD::IVHACD* interface) const
    {
        if (interface != nullptr)
            interface->Release();
    }
};

using VHACDInterface = std::unique_ptr<VHACD::IVHACD, VHACDInterfaceDeleter>;

static_assert(sizeof(std::atomic<int32_t>) == sizeof(int32_t));

struct CancelOnRequest final : VHACD::IVHACD::IUserCallback
{
    VHACD::IVHACD* target = nullptr;
    int32_t* cancel = nullptr;

    bool requested() const
    {
        return cancel != nullptr && reinterpret_cast<const std::atomic<int32_t>*>(cancel)->load() != 0;
    }

    void Update(double, double, const char*, const char*) override
    {
        if (requested())
            target->Cancel();
    }
};

} // namespace

static JPH_ShapeRef CreateDecomposedShape(
    const JPH_Vec3* points,
    uint32_t pointCount,
    const uint32_t* triangles,
    uint32_t triangleCount,
    const JPH_Vec3* scale,
    bool precise,
    int32_t* cancel = nullptr)
{
    if (points == nullptr || triangles == nullptr || pointCount == 0 || triangleCount == 0 || triangleCount % 3 != 0 || scale == nullptr)
        return nullptr;

    VHACDInterface vhacd(VHACD::CreateVHACD());
    if (vhacd == nullptr)
        return nullptr;

    VHACD::IVHACD::Parameters parameters;
    CancelOnRequest progress;
    progress.target = vhacd.get();
    progress.cancel = cancel;
    parameters.m_callback = cancel != nullptr ? &progress : nullptr;
    parameters.m_logger = nullptr;
    parameters.m_taskRunner = nullptr;
    parameters.m_maxConvexHulls = 16;
    parameters.m_resolution = precise ? 200000 : 5000;
    parameters.m_minimumVolumePercentErrorAllowed = precise ? 1.0 : 4.0;
    parameters.m_maxRecursionDepth = precise ? 10 : 4;
    parameters.m_shrinkWrap = true;
    parameters.m_fillMode = VHACD::FillMode::FLOOD_FILL;
    parameters.m_maxNumVerticesPerCH = 64;
    parameters.m_asyncACD = false;
    parameters.m_minEdgeLength = 2;
    parameters.m_findBestPlane = false;

    if (!vhacd->Compute((const float*)points, pointCount, triangles, triangleCount / 3, parameters) || progress.requested())
        return nullptr;

    JPH::Vec3 shapeScale = ToJPHVec3(*scale);

    JPH::StaticCompoundShapeSettings compoundSettings;
    const uint32_t numHulls = vhacd->GetNConvexHulls();
    for (uint32_t i = 0; i < numHulls; ++i)
    {
        VHACD::IVHACD::ConvexHull hull;
        if (!vhacd->GetConvexHull(i, hull))
            return nullptr;

        JPH::Array<JPH::Vec3> hullPoints;
        hullPoints.reserve(hull.m_points.size());
        for (const VHACD::Vertex& vertex : hull.m_points)
            hullPoints.emplace_back(
                (float)vertex.mX * shapeScale.GetX(),
                (float)vertex.mY * shapeScale.GetY(),
                (float)vertex.mZ * shapeScale.GetZ());

        if (hullPoints.size() < 4)
            continue;

        JPH::Ref<JPH::ConvexHullShapeSettings> hullSettings = new JPH::ConvexHullShapeSettings(hullPoints);
        compoundSettings.AddShape(JPH::Vec3::sZero(), JPH::Quat::sIdentity(), hullSettings.GetPtr());
    }

    JPH::ShapeSettings::ShapeResult compoundResult = compoundSettings.Create();
    if (compoundResult.HasError())
        return nullptr;

    JPH::Shape* shape = compoundResult.Get().GetPtr();
    shape->AddRef();
    return shape;
}

JPH_ShapeRef JPH_VHACD_Compound_Create(
    const JPH_Vec3* points, uint32_t pointCount,
    const uint32_t* triangles, uint32_t triangleCount, const JPH_Vec3* scale)
{
    return CreateDecomposedShape(points, pointCount, triangles, triangleCount, scale, true);
}

JPH_ShapeRef JPH_VHACD_Compound_CreateCancellable(
    const JPH_Vec3* points, uint32_t pointCount,
    const uint32_t* triangles, uint32_t triangleCount, const JPH_Vec3* scale, int32_t* cancel)
{
    return CreateDecomposedShape(points, pointCount, triangles, triangleCount, scale, true, cancel);
}

JPH_ShapeRef JPH_VHACD_Compound_CreateDefault(
    const JPH_Vec3* points, uint32_t pointCount,
    const uint32_t* triangles, uint32_t triangleCount, const JPH_Vec3* scale)
{
    return CreateDecomposedShape(points, pointCount, triangles, triangleCount, scale, false);
}
