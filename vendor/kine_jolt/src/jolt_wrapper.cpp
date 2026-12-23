
#include "jph_api.h"
#include <unordered_set>

#include <Jolt/Jolt.h>
#include <Jolt/Core/Factory.h>
#include <Jolt/Core/JobSystemSingleThreaded.h>
#include <Jolt/Core/JobSystemThreadPool.h>
#include <Jolt/Core/TempAllocator.h>
#include <Jolt/Math/Matrix.h>
#include <Jolt/Math/EigenValueSymmetric.h>
#include <Jolt/Geometry/ClosestPoint.h>
#include <Jolt/Physics/Body/Body.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Body/BodyFilter.h>
#include <Jolt/Physics/Body/BodyInterface.h>
#include <Jolt/Physics/Body/BodyLock.h>
#include <Jolt/Physics/Body/BodyLockMulti.h>
#include <Jolt/Physics/Body/MotionProperties.h>
#include <Jolt/Physics/Collision/CastResult.h>
#include <Jolt/Physics/Collision/CollideShape.h>
#include <Jolt/Physics/Collision/CollisionCollector.h>
#include <Jolt/Physics/Collision/CollisionCollectorImpl.h>
#include <Jolt/Physics/Collision/CollisionDispatch.h>
#include <Jolt/Physics/Collision/ContactListener.h>
#include <Jolt/Physics/Collision/GroupFilterTable.h>
#include <Jolt/Physics/Collision/NarrowPhaseQuery.h>
#include <Jolt/Physics/Collision/RayCast.h>
#include <Jolt/Physics/Collision/SimShapeFilter.h>
#include <Jolt/Physics/Collision/Shape/BoxShape.h>
#include <Jolt/Physics/Collision/Shape/CapsuleShape.h>
#include <Jolt/Physics/Collision/Shape/CompoundShape.h>
#include <Jolt/Physics/Collision/Shape/ConvexHullShape.h>
#include <Jolt/Physics/Collision/Shape/CylinderShape.h>
#include <Jolt/Physics/Collision/Shape/MeshShape.h>
#include <Jolt/Physics/Collision/Shape/OffsetCenterOfMassShape.h>
#include <Jolt/Physics/Collision/Shape/RotatedTranslatedShape.h>
#include <Jolt/Physics/Collision/Shape/ScaledShape.h>
#include <Jolt/Physics/Collision/Shape/SphereShape.h>
#include <Jolt/Physics/Collision/Shape/StaticCompoundShape.h>
#include <Jolt/Physics/Collision/Shape/TriangleShape.h>
#include <Jolt/Physics/Collision/ShapeCast.h>
#include <Jolt/Physics/Constraints/Constraint.h>
#include <Jolt/Physics/Constraints/DistanceConstraint.h>
#include <Jolt/Physics/Constraints/FixedConstraint.h>
#include <Jolt/Physics/Constraints/HingeConstraint.h>
#include <Jolt/Physics/Constraints/PointConstraint.h>
#include <Jolt/Physics/Constraints/SixDOFConstraint.h>
#include <Jolt/Physics/Constraints/SliderConstraint.h>
#include <Jolt/Physics/Constraints/TwoBodyConstraint.h>
#include <Jolt/Physics/PhysicsSettings.h>
#include <Jolt/Physics/PhysicsSystem.h>
#include <Jolt/Physics/SoftBody/SoftBodyCreationSettings.h>
#include <Jolt/Physics/SoftBody/SoftBodyMotionProperties.h>
#include <Jolt/RegisterTypes.h>


#include <algorithm>
#include <array>
#include <atomic>
#include <cfloat>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cstring>
#include <deque>
#include <memory>
#include <mutex>
#include <vector>


namespace {

// Rigid Parts store their two contact weights in Jolt's per-body user data.
constexpr uint64_t kMaterialWeightsFlag = uint64_t{1} << 63;

uint64_t PackMaterialWeights(float friction, float restitution) {
	uint32_t frictionBits, restitutionBits;
	std::memcpy(&frictionBits, &friction, sizeof(frictionBits));
	std::memcpy(&restitutionBits, &restitution, sizeof(restitutionBits));
	return kMaterialWeightsFlag | (uint64_t{restitutionBits} << 32) | frictionBits;
}

uint64_t GetMaterialWeights(const JPH::Body &body) {
	const uint64_t data = body.GetUserData();
	return body.IsRigidBody() && (data & kMaterialWeightsFlag) != 0 ? data : 0;
}

float GetMaterialWeight(uint64_t weights, unsigned shift) {
	if (weights == 0)
		return 1.0f;
	const uint32_t bits = static_cast<uint32_t>((weights & ~kMaterialWeightsFlag) >> shift);
	float weight;
	std::memcpy(&weight, &bits, sizeof(weight));
	return weight;
}

float WeightedContactValue(float a, float b, float weightA, float weightB) {
	const float total = weightA + weightB;
	return total > 0.0f ? (a * weightA + b * weightB) / total : 0.5f * (a + b);
}

float CombineFriction(const JPH::Body &a, const JPH::SubShapeID &, const JPH::Body &b, const JPH::SubShapeID &) {
	const uint64_t weightsA = GetMaterialWeights(a), weightsB = GetMaterialWeights(b);
	if (weightsA == 0 && weightsB == 0)
		return std::sqrt(a.GetFriction() * b.GetFriction());
	return WeightedContactValue(a.GetFriction(), b.GetFriction(), GetMaterialWeight(weightsA, 0), GetMaterialWeight(weightsB, 0));
}

float CombineRestitution(const JPH::Body &a, const JPH::SubShapeID &, const JPH::Body &b, const JPH::SubShapeID &) {
	const uint64_t weightsA = GetMaterialWeights(a), weightsB = GetMaterialWeights(b);
	if (weightsA == 0 && weightsB == 0)
		return std::max(a.GetRestitution(), b.GetRestitution());
	return WeightedContactValue(a.GetRestitution(), b.GetRestitution(), GetMaterialWeight(weightsA, 32), GetMaterialWeight(weightsB, 32));
}

void TraceJolt(const char *format, ...) {
	std::fputs("[Jolt] ", stderr);
	va_list arguments;
	va_start(arguments, format);
	std::vfprintf(stderr, format, arguments);
	va_end(arguments);
	std::fputc('\n', stderr);
	std::fflush(stderr);
}

class BodyIDFilter final : public JPH::BodyFilter {
  public:
	BodyIDFilter(const JPH_BodyID *bodyIDs, uint32_t count, JPH_RayFilterMode mode)
		: mBodyIDs(bodyIDs), mCount(count),
		  mInclude(mode == JPH_RayFilterMode_Include || mode == JPH_RayFilterMode_IncludeSorted),
		  mSorted(mode == JPH_RayFilterMode_IncludeSorted) {
		if (!mSorted && count > kLinearScanLimit)
			Build();
	}

	bool ShouldCollide(const JPH::BodyID &bodyID) const override {
		return mInclude ? Contains(bodyID) : !Contains(bodyID);
	}

	bool ShouldCollideLocked(const JPH::Body &body) const override {
		return ShouldCollide(body.GetID());
	}

  private:
	static constexpr uint32_t kLinearScanLimit = 24;

	static constexpr JPH_BodyID kEmptySlot = 0xfffffffeu;

	static thread_local std::vector<JPH_BodyID> sSlots;

	static uint32_t Hash(JPH_BodyID id) {

		return id * 2654435761u;
	}

	void Build() {
		uint32_t capacity = kLinearScanLimit * 2;
		while (capacity < mCount * 2)
			capacity <<= 1;

		sSlots.resize(capacity);
		std::fill(sSlots.begin(), sSlots.end(), kEmptySlot);

		const uint32_t mask = capacity - 1;
		for (uint32_t i = 0; i < mCount; ++i) {
			uint32_t slot = Hash(mBodyIDs[i]) & mask;
			while (sSlots[slot] != kEmptySlot)
				slot = (slot + 1) & mask;
			sSlots[slot] = mBodyIDs[i];
		}
	}

	bool Contains(const JPH::BodyID &bodyID) const {
		const JPH_BodyID packedID = bodyID.GetIndexAndSequenceNumber();

		if (mCount <= kLinearScanLimit) {
			for (uint32_t i = 0; i < mCount; ++i)
				if (mBodyIDs[i] == packedID)
					return true;
			return false;
		}

		if (mSorted)
			return std::binary_search(mBodyIDs, mBodyIDs + mCount, packedID);

		const uint32_t mask = static_cast<uint32_t>(sSlots.size()) - 1;
		uint32_t slot = Hash(packedID) & mask;
		for (;;) {
			const JPH_BodyID stored = sSlots[slot];
			if (stored == kEmptySlot)
				return false;
			if (stored == packedID)
				return true;
			slot = (slot + 1) & mask;
		}
	}

	const JPH_BodyID *mBodyIDs;
	uint32_t mCount;
	bool mInclude;
	bool mSorted;
};

thread_local std::vector<JPH_BodyID> BodyIDFilter::sSlots;

inline JPH::Vec3 ToJPH(const JPH_Vec3 &v) {
	return JPH::Vec3(v.x, v.y, v.z);
}

inline JPH::RVec3 ToJPH(const JPH_RVec3 &v) {
	return JPH::RVec3(
		static_cast<JPH::Real>(v.x),
		static_cast<JPH::Real>(v.y),
		static_cast<JPH::Real>(v.z));
}

inline JPH::Quat ToJPH(const JPH_Quat &q) {
	return JPH::Quat(q.x, q.y, q.z, q.w);
}

inline JPH_Vec3 FromJPH(JPH::Vec3Arg v) {
	return JPH_Vec3{v.GetX(), v.GetY(), v.GetZ()};
}

inline JPH_RVec3 FromJPH(JPH::RVec3Arg v) {
	return JPH_RVec3{
		static_cast<double>(v.GetX()),
		static_cast<double>(v.GetY()),
		static_cast<double>(v.GetZ())};
}

inline JPH_Quat FromJPH(JPH::QuatArg q) {
	return JPH_Quat{q.GetX(), q.GetY(), q.GetZ(), q.GetW()};
}

inline JPH::EMotionType ToMotionType(int32_t motionType) {
	switch (motionType) {
	case 0:
		return JPH::EMotionType::Static;
	case 1:
		return JPH::EMotionType::Kinematic;
	default:
		return JPH::EMotionType::Dynamic;
	}
}

inline JPH::EActivation ToActivation(int32_t activationMode) {
	return activationMode == 0
			   ? JPH::EActivation::Activate
			   : JPH::EActivation::DontActivate;
}

inline JPH::BodyID ToBodyID(JPH_BodyID id) {
	return JPH::BodyID(id);
}

inline JPH::Body *ToBody(JPH_BodyRef body) {
	return reinterpret_cast<JPH::Body *>(body);
}

inline JPH::BodyInterface *ToBodyInterface(JPH_BodyInterfaceRef bi) {
	return reinterpret_cast<JPH::BodyInterface *>(bi);
}

inline JPH::PhysicsSystem *ToPhysicsSystem(JPH_PhysicsSystemRef ps) {
	return reinterpret_cast<JPH::PhysicsSystem *>(ps);
}

#include "rope_constraint.inc"

inline JPH::Shape *ToShape(JPH_ShapeRef shape) {
	return reinterpret_cast<JPH::Shape *>(shape);
}

inline JPH::BodyCreationSettings *ToBCS(JPH_BodyCreationSettingsRef s) {
	return reinterpret_cast<JPH::BodyCreationSettings *>(s);
}

inline JPH::MotionProperties *ToMotionProperties(JPH_MotionPropertiesRef mp) {
	return reinterpret_cast<JPH::MotionProperties *>(mp);
}
class BPLayerInterfaceTable final : public JPH::BroadPhaseLayerInterface {
  public:
	BPLayerInterfaceTable(uint32_t numObjectLayers, uint32_t numBroadPhaseLayers)
		: mNumBroadPhaseLayers(numBroadPhaseLayers) {
		mObjectToBroadPhase.assign(numObjectLayers, JPH::BroadPhaseLayer(0));
	}

	void MapObjectToBroadPhaseLayer(uint32_t objectLayer, uint32_t broadPhaseLayer) {
		if (objectLayer < mObjectToBroadPhase.size() && broadPhaseLayer < mNumBroadPhaseLayers)
			mObjectToBroadPhase[objectLayer] = JPH::BroadPhaseLayer(static_cast<JPH::uint8>(broadPhaseLayer));
	}

	JPH::uint GetNumBroadPhaseLayers() const override {
		return mNumBroadPhaseLayers;
	}

	JPH::BroadPhaseLayer GetBroadPhaseLayer(JPH::ObjectLayer inLayer) const override {
		if (inLayer >= mObjectToBroadPhase.size())
			return JPH::BroadPhaseLayer(0);
		return mObjectToBroadPhase[inLayer];
	}

#if defined(JPH_EXTERNAL_PROFILE) || defined(JPH_PROFILE_ENABLED)
	const char *GetBroadPhaseLayerName(JPH::BroadPhaseLayer inLayer) const override {
		return "Layer";
	}
#endif

  private:
	std::vector<JPH::BroadPhaseLayer> mObjectToBroadPhase;
	JPH::uint mNumBroadPhaseLayers;
};

class ObjectLayerPairFilterTable final : public JPH::ObjectLayerPairFilter {
  public:
	explicit ObjectLayerPairFilterTable(uint32_t numObjectLayers)
		: mNumObjectLayers(numObjectLayers) {
		mTable.assign(static_cast<size_t>(numObjectLayers) * numObjectLayers, false);
	}

	void EnableCollision(uint32_t layer1, uint32_t layer2) {
		SetPair(layer1, layer2, true);
	}

	void DisableCollision(uint32_t layer1, uint32_t layer2) {
		SetPair(layer1, layer2, false);
	}

	bool ShouldCollide(JPH::ObjectLayer inObject1, JPH::ObjectLayer inObject2) const override {
		if (inObject1 >= mNumObjectLayers || inObject2 >= mNumObjectLayers)
			return false;
		return mTable[Index(inObject1, inObject2)];
	}

  private:
	size_t Index(uint32_t a, uint32_t b) const {
		return static_cast<size_t>(a) * mNumObjectLayers + b;
	}

	void SetPair(uint32_t a, uint32_t b, bool value) {
		if (a >= mNumObjectLayers || b >= mNumObjectLayers)
			return;

		mTable[Index(a, b)] = value;
		mTable[Index(b, a)] = value;
	}

	std::vector<bool> mTable;
	uint32_t mNumObjectLayers;
};

class ObjectVsBroadPhaseLayerFilterTable final : public JPH::ObjectVsBroadPhaseLayerFilter {
  public:
	ObjectVsBroadPhaseLayerFilterTable(
		const BPLayerInterfaceTable &bpInterface,
		uint32_t numBroadPhaseLayers,
		const ObjectLayerPairFilterTable &objectLayerPairFilter,
		uint32_t numObjectLayers)
		: mNumBroadPhaseLayers(numBroadPhaseLayers) {
		mTable.assign(static_cast<size_t>(numObjectLayers) * numBroadPhaseLayers, false);

		for (uint32_t objectLayer1 = 0; objectLayer1 < numObjectLayers; ++objectLayer1) {
			for (uint32_t objectLayer2 = 0; objectLayer2 < numObjectLayers; ++objectLayer2) {
				if (!objectLayerPairFilter.ShouldCollide(
						static_cast<JPH::ObjectLayer>(objectLayer1),
						static_cast<JPH::ObjectLayer>(objectLayer2)))
					continue;

				JPH::BroadPhaseLayer bpLayer =
					bpInterface.GetBroadPhaseLayer(static_cast<JPH::ObjectLayer>(objectLayer2));

				mTable[Index(objectLayer1, static_cast<JPH::uint8>(bpLayer))] = true;
			}
		}
	}

	bool ShouldCollide(JPH::ObjectLayer inLayer1, JPH::BroadPhaseLayer inLayer2) const override {
		if (mNumBroadPhaseLayers == 0 || inLayer1 >= mTable.size() / mNumBroadPhaseLayers || static_cast<JPH::uint8>(inLayer2) >= mNumBroadPhaseLayers)
			return false;
		return mTable[Index(inLayer1, static_cast<JPH::uint8>(inLayer2))];
	}

  private:
	size_t Index(uint32_t objectLayer, uint32_t bpLayer) const {
		return static_cast<size_t>(objectLayer) * mNumBroadPhaseLayers + bpLayer;
	}

	std::vector<bool> mTable;
	uint32_t mNumBroadPhaseLayers;
};

enum class ContactEventType : uint8_t {
	Added,
	Persisted,
	Removed,
};

struct ContactEvent {
	ContactEventType type;
	JPH_BodyID body1;
	JPH_BodyID body2;
	uint32_t subShapeID1;
	uint32_t subShapeID2;
	JPH_ContactManifoldData manifold;
};

class ManagedContactListener final : public JPH::ContactListener {
  public:
	static constexpr size_t kMaxQueuedEvents = 8192;

	JPH::ValidateResult OnContactValidate(
		const JPH::Body &a,
		const JPH::Body &b,
		JPH::RVec3Arg,
		const JPH::CollideShapeResult &) override {
		return excluded.count(Pair(a.GetID().GetIndexAndSequenceNumber(), b.GetID().GetIndexAndSequenceNumber()))
			? JPH::ValidateResult::RejectAllContactsForThisBodyPair
			: JPH::ValidateResult::AcceptAllContactsForThisBodyPair;
	}

	static uint64_t Pair(uint32_t a, uint32_t b) {
		return (uint64_t(std::min(a,b)) << 32) | std::max(a,b);
	}
	// Called on the simulation thread between updates (no contact callbacks running).
	void SetExcluded(JPH::BodyInterface &bi, const uint32_t *pairs, uint32_t count) {
		std::unordered_set<uint64_t> next;
		for (uint32_t i = 0; i < count; ++i) next.insert(Pair(pairs[i*2],pairs[i*2+1]));
		if (next == excluded) return;
		auto invalidate = [&](uint64_t key) {
			for (uint32_t raw : {uint32_t(key >> 32),uint32_t(key)}) {
				JPH::BodyID id(raw);
				if (bi.IsAdded(id)) {
					bi.InvalidateContactCache(id);
					if (bi.GetMotionType(id) == JPH::EMotionType::Dynamic) bi.ActivateBody(id);
				}
			}
		};
		for (auto key : excluded) if (!next.count(key)) invalidate(key);
		for (auto key : next) if (!excluded.count(key)) invalidate(key);
		excluded.swap(next);
	}
	std::unordered_set<uint64_t> excluded;

	void OnContactAdded(
		const JPH::Body &inBody1,
		const JPH::Body &inBody2,
		const JPH::ContactManifold &inManifold,
		JPH::ContactSettings &) override {
		Push(ContactEventType::Added, inBody1, inBody2, &inManifold, nullptr);
	}

	void OnContactPersisted(
		const JPH::Body &inBody1,
		const JPH::Body &inBody2,
		const JPH::ContactManifold &inManifold,
		JPH::ContactSettings &) override {

		(void)inBody1;
		(void)inBody2;
		(void)inManifold;
	}

	void OnContactRemoved(const JPH::SubShapeIDPair &inSubShapePair) override {
		Push(ContactEventType::Removed, inSubShapePair);
	}

	uint32_t Poll(const JPH_ContactListener_Procs &procs, uint32_t maxEvents) {
		std::deque<ContactEvent> drained;

		{
			std::lock_guard<std::mutex> lock(mMutex);

			size_t count = (maxEvents == 0)
							   ? mQueue.size()
							   : std::min<size_t>(maxEvents, mQueue.size());

			for (size_t i = 0; i < count; ++i) {
				drained.push_back(std::move(mQueue.front()));
				mQueue.pop_front();
			}
		}

		for (const ContactEvent &event : drained) {
			switch (event.type) {
			case ContactEventType::Added:
				if (procs.OnContactAdded != nullptr)
					procs.OnContactAdded(event.body1, event.body2, &event.manifold);
				break;

			case ContactEventType::Persisted:
				if (procs.OnContactPersisted != nullptr)
					procs.OnContactPersisted(event.body1, event.body2, &event.manifold);
				break;

			case ContactEventType::Removed:
				if (procs.OnContactRemoved != nullptr)
					procs.OnContactRemoved(event.body1, event.body2, event.subShapeID1, event.subShapeID2);
				break;
			}
		}

		return static_cast<uint32_t>(drained.size());
	}

  private:
	static JPH_ContactManifoldData CopyManifold(const JPH::ContactManifold &inManifold) {
		JPH_ContactManifoldData data{};

		data.normal = FromJPH(inManifold.mWorldSpaceNormal);
		data.penetrationDepth = inManifold.mPenetrationDepth;

		JPH::uint numPoints = std::min<JPH::uint>(
			static_cast<JPH::uint>(inManifold.mRelativeContactPointsOn1.size()),
			4);
		data.numContactPoints = numPoints;

		for (JPH::uint i = 0; i < numPoints; ++i) {
			JPH::RVec3 worldPoint = inManifold.mBaseOffset + inManifold.mRelativeContactPointsOn1[i];
			data.contactPoints[i] = FromJPH(worldPoint);
		}

		return data;
	}

	void Push(
		ContactEventType type,
		const JPH::Body &inBody1,
		const JPH::Body &inBody2,
		const JPH::ContactManifold *inManifold,
		const void *) {
		ContactEvent event{};
		event.type = type;
		event.body1 = inBody1.GetID().GetIndexAndSequenceNumber();
		event.body2 = inBody2.GetID().GetIndexAndSequenceNumber();
		event.subShapeID1 = 0;
		event.subShapeID2 = 0;

		if (inManifold != nullptr) {
			event.manifold = CopyManifold(*inManifold);
			JPH::RVec3 point = inManifold->mBaseOffset;
			if (!inManifold->mRelativeContactPointsOn1.empty())
				point += inManifold->mRelativeContactPointsOn1[0];
			event.manifold.relativeVelocity = FromJPH(inBody2.GetPointVelocity(point) - inBody1.GetPointVelocity(point));
		}

		Enqueue(std::move(event));
	}

	void Push(ContactEventType type, const JPH::SubShapeIDPair &inSubShapePair) {
		ContactEvent event{};
		event.type = type;
		event.body1 = inSubShapePair.GetBody1ID().GetIndexAndSequenceNumber();
		event.body2 = inSubShapePair.GetBody2ID().GetIndexAndSequenceNumber();
		event.subShapeID1 = inSubShapePair.GetSubShapeID1().GetValue();
		event.subShapeID2 = inSubShapePair.GetSubShapeID2().GetValue();

		Enqueue(std::move(event));
	}

	void Enqueue(ContactEvent &&event) {
		std::lock_guard<std::mutex> lock(mMutex);

		if (mQueue.size() >= kMaxQueuedEvents)
			mQueue.pop_front();

		mQueue.push_back(std::move(event));
	}

	std::mutex mMutex;
	std::deque<ContactEvent> mQueue;
};

JPH::TempAllocator *sJphTempAllocator = nullptr;
JPH::Ref<JPH::GroupFilterTable> sWeldGroupFilter;
bool sJphInitialized = false;
int32_t sJphUsers = 0;

} // namespace
int32_t JPH_Init(void) {
	if (sJphInitialized) {
		sJphUsers += 1;
		return 1;
	}

	JPH::RegisterDefaultAllocator();
	JPH::Trace = TraceJolt;

	JPH::Factory::sInstance = new JPH::Factory();
	JPH::RegisterTypes();

	sJphTempAllocator = new JPH::TempAllocatorImplWithMallocFallback(32 * 1024 * 1024);
	sWeldGroupFilter = new JPH::GroupFilterTable(1);

	sJphInitialized = true;
	sJphUsers = 1;
	return 1;
}

void JPH_Shutdown(void) {
	if (!sJphInitialized)
		return;

	sJphUsers -= 1;
	if (sJphUsers > 0)
		return;

	sJphUsers = 0;
	delete sJphTempAllocator;
	sJphTempAllocator = nullptr;
	sWeldGroupFilter = nullptr;

	JPH::UnregisterTypes();

	delete JPH::Factory::sInstance;
	JPH::Factory::sInstance = nullptr;

	sJphInitialized = false;
}

uint32_t JPH_Get_Num_Cores(void) {
	return JPH::thread::hardware_concurrency() == 0
			   ? 1
			   : static_cast<uint32_t>(JPH::thread::hardware_concurrency());
}

struct WorkerThreadTally {
	std::atomic<int> live{0};
};

WorkerThreadTally &worker_tally() {
	static WorkerThreadTally tally;
	return tally;
}

JPH_JobSystemRef JPH_JobSystemThreadPool_Create(const JPH_JobSystemConfig *config) {
	if (config == nullptr)
		return nullptr;

	if (config->maxConcurrency <= 1)
		return new JPH::JobSystemSingleThreaded(JPH::cMaxPhysicsJobs);

	auto *pool = new JPH::JobSystemThreadPool(
		JPH::cMaxPhysicsJobs,
		JPH::cMaxPhysicsBarriers,
		static_cast<int>(config->maxConcurrency - 1));

	if (config->observeThreads != 0) {

		worker_tally().live.store(0, std::memory_order_relaxed);
		pool->SetThreadInitFunction([](int) {
			worker_tally().live.fetch_add(1, std::memory_order_relaxed);
		});
		pool->SetThreadExitFunction([](int) {
			worker_tally().live.fetch_sub(1, std::memory_order_relaxed);
		});
	}

	return pool;
}

uint32_t JPH_JobSystem_Get_Num_Threads(JPH_JobSystemRef jobSystem) {
	if (jobSystem == nullptr)
		return 0;

	JPH::JobSystem *system = reinterpret_cast<JPH::JobSystem *>(jobSystem);
	const int concurrency = system->GetMaxConcurrency();
	return concurrency < 0 ? 0u : static_cast<uint32_t>(concurrency);
}

uint32_t JPH_JobSystem_Get_Observed_Thread_Count(JPH_JobSystemRef jobSystem) {
	if (jobSystem == nullptr)
		return 0;

	const int live = worker_tally().live.load(std::memory_order_relaxed);
	return static_cast<uint32_t>(live > 0 ? live + 1 : 1);
}

void JPH_JobSystem_Destroy(JPH_JobSystemRef jobSystem) {
	delete reinterpret_cast<JPH::JobSystem *>(jobSystem);
}

JPH_BroadPhaseLayerInterfaceRef JPH_BroadPhaseLayerInterfaceTable_Create(
	uint32_t numObjectLayers,
	uint32_t numBroadPhaseLayers) {
	if (numObjectLayers == 0 || numBroadPhaseLayers == 0 || numBroadPhaseLayers > 256)
		return nullptr;

	return new BPLayerInterfaceTable(numObjectLayers, numBroadPhaseLayers);
}

void JPH_BroadPhaseLayerInterfaceTable_Destroy(JPH_BroadPhaseLayerInterfaceRef bpInterface) {
	delete reinterpret_cast<BPLayerInterfaceTable *>(bpInterface);
}

void JPH_BroadPhaseLayerInterfaceTable_MapObjectToBroadPhaseLayer(
	JPH_BroadPhaseLayerInterfaceRef bpInterface,
	uint32_t objectLayer,
	uint32_t broadPhaseLayer) {
	if (bpInterface == nullptr)
		return;

	reinterpret_cast<BPLayerInterfaceTable *>(bpInterface)
		->MapObjectToBroadPhaseLayer(objectLayer, broadPhaseLayer);
}

JPH_ObjectLayerPairFilterRef JPH_ObjectLayerPairFilterTable_Create(uint32_t numObjectLayers) {
	if (numObjectLayers == 0)
		return nullptr;

	return new ObjectLayerPairFilterTable(numObjectLayers);
}

void JPH_ObjectLayerPairFilterTable_Destroy(JPH_ObjectLayerPairFilterRef filter) {
	delete reinterpret_cast<ObjectLayerPairFilterTable *>(filter);
}

void JPH_ObjectLayerPairFilterTable_EnableCollision(
	JPH_ObjectLayerPairFilterRef filter,
	uint32_t layer1,
	uint32_t layer2) {
	if (filter == nullptr)
		return;

	reinterpret_cast<ObjectLayerPairFilterTable *>(filter)->EnableCollision(layer1, layer2);
}

void JPH_ObjectLayerPairFilterTable_DisableCollision(
	JPH_ObjectLayerPairFilterRef filter,
	uint32_t layer1,
	uint32_t layer2) {
	if (filter == nullptr)
		return;

	reinterpret_cast<ObjectLayerPairFilterTable *>(filter)->DisableCollision(layer1, layer2);
}

int32_t JPH_ObjectLayerPairFilterTable_ShouldCollide(
	JPH_ObjectLayerPairFilterRef filter,
	uint32_t layer1,
	uint32_t layer2) {
	if (filter == nullptr)
		return 0;

	return reinterpret_cast<ObjectLayerPairFilterTable *>(filter)->ShouldCollide(
			   static_cast<JPH::ObjectLayer>(layer1),
			   static_cast<JPH::ObjectLayer>(layer2))
			   ? 1
			   : 0;
}

JPH_ObjectVsBroadPhaseLayerFilterRef JPH_ObjectVsBroadPhaseLayerFilterTable_Create(
	JPH_BroadPhaseLayerInterfaceRef bpInterface,
	uint32_t numBroadPhaseLayers,
	JPH_ObjectLayerPairFilterRef objectLayerPairFilter,
	uint32_t numObjectLayers) {
	if (bpInterface == nullptr || objectLayerPairFilter == nullptr || numBroadPhaseLayers == 0 || numBroadPhaseLayers > 256 || numObjectLayers == 0)
		return nullptr;

	return new ObjectVsBroadPhaseLayerFilterTable(
		*reinterpret_cast<BPLayerInterfaceTable *>(bpInterface),
		numBroadPhaseLayers,
		*reinterpret_cast<ObjectLayerPairFilterTable *>(objectLayerPairFilter),
		numObjectLayers);
}

void JPH_ObjectVsBroadPhaseLayerFilterTable_Destroy(JPH_ObjectVsBroadPhaseLayerFilterRef filter) {
	delete reinterpret_cast<ObjectVsBroadPhaseLayerFilterTable *>(filter);
}

int32_t JPH_ObjectVsBroadPhaseLayerFilterTable_ShouldCollide(
	JPH_ObjectVsBroadPhaseLayerFilterRef filter,
	uint32_t objectLayer,
	uint32_t broadPhaseLayer) {
	if (filter == nullptr)
		return 0;

	return reinterpret_cast<ObjectVsBroadPhaseLayerFilterTable *>(filter)->ShouldCollide(
			   static_cast<JPH::ObjectLayer>(objectLayer),
			   JPH::BroadPhaseLayer(static_cast<JPH::uint8>(broadPhaseLayer)))
			   ? 1
			   : 0;
}

JPH_ShapeRef JPH_BoxShape_Create(const JPH_Vec3 *halfExtent, float convexRadius) {
	if (halfExtent == nullptr)
		return nullptr;

	JPH::BoxShapeSettings settings(ToJPH(*halfExtent), convexRadius);
	JPH::ShapeSettings::ShapeResult result = settings.Create();

	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

JPH_ShapeRef JPH_SphereShape_Create(float radius) {
	JPH::SphereShapeSettings settings(radius);
	JPH::ShapeSettings::ShapeResult result = settings.Create();

	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

JPH_ShapeRef JPH_CylinderShape_Create(float halfHeight, float radius, float convexRadius) {
	if (halfHeight <= 0.0f || radius <= 0.0f)
		return nullptr;

	const float clampedConvexRadius = std::max(0.0f, std::min(convexRadius, std::min(halfHeight, radius)));
	JPH::CylinderShapeSettings settings(halfHeight, radius, clampedConvexRadius);
	JPH::ShapeSettings::ShapeResult result = settings.Create();

	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

JPH_ShapeRef JPH_ConvexHullShape_Create(
	const JPH_Vec3 *points,
	uint32_t pointCount,
	float maxConvexRadius) {
	if (points == nullptr || pointCount < 4)
		return nullptr;

	JPH::Array<JPH::Vec3> hullPoints;
	hullPoints.reserve(pointCount);
	for (uint32_t i = 0; i < pointCount; ++i)
		hullPoints.push_back(ToJPH(points[i]));

	JPH::ConvexHullShapeSettings settings(hullPoints, maxConvexRadius);
	JPH::ShapeSettings::ShapeResult result = settings.Create();
	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

JPH_ShapeRef JPH_MeshShape_Create(const JPH_Triangle *triangles, uint32_t triangleCount) {
	if (triangles == nullptr || triangleCount == 0)
		return nullptr;

	JPH::TriangleList triangleList;
	triangleList.reserve(triangleCount);
	for (uint32_t i = 0; i < triangleCount; ++i) {
		const JPH_Triangle &triangle = triangles[i];
		triangleList.emplace_back(
			ToJPH(triangle.v1),
			ToJPH(triangle.v2),
			ToJPH(triangle.v3),
			0);
	}

	JPH::MeshShapeSettings settings(triangleList);
	JPH::ShapeSettings::ShapeResult result = settings.Create();
	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

void JPH_Shape_AddRef(JPH_ShapeRef shape) {
	if (shape != nullptr)
		ToShape(shape)->AddRef();
}

void JPH_Shape_Destroy(JPH_ShapeRef shape) {
	if (shape != nullptr)
		ToShape(shape)->Release();
}

namespace {

constexpr int kTrianglesPerBlock = 512;

struct TriangleCollector {
	JPH_Vec3 *outVertices;
	int32_t maxTriangles;
	int32_t written = 0;
	int32_t total = 0;
	bool truncated = false;
};

bool CollectLeafTriangles(
	const JPH::Shape *shape,
	const JPH::Vec3 &positionCOM,
	const JPH::Quat &rotation,
	TriangleCollector &io) {

	JPH::AABox box = shape->GetWorldSpaceBounds(
		JPH::Mat44::sRotationTranslation(rotation, positionCOM),
		JPH::Vec3::sOne());

	JPH::Shape::GetTrianglesContext context;
	shape->GetTrianglesStart(context, box, positionCOM, rotation, JPH::Vec3::sOne());

	JPH::Float3 scratch[3 * kTrianglesPerBlock];

	for (;;) {
		const int32_t found = shape->GetTrianglesNext(
			context,
			kTrianglesPerBlock,
			scratch,
			nullptr);
		if (found <= 0)
			return true;

		io.total += found;

		const int32_t room = io.maxTriangles - io.written;
		if (room > 0) {
			const int32_t keep = found < room ? found : room;
			for (int32_t i = 0; i < keep; ++i) {
				JPH_Vec3 *dst = io.outVertices + (io.written + i) * 3;
				for (int32_t corner = 0; corner < 3; ++corner) {
					const JPH::Float3 &v = scratch[i * 3 + corner];
					dst[corner] = JPH_Vec3{v.x, v.y, v.z};
				}
			}
			io.written += keep;
		}

		if (io.written >= io.maxTriangles) {

			if (io.total > io.maxTriangles) {
				io.truncated = true;
				return false;
			}
		}
	}
}

void CollectTrianglesRecursive(
	const JPH::Shape *shape,
	const JPH::Vec3 &positionCOM,
	const JPH::Quat &rotation,
	TriangleCollector &io) {
	if (io.truncated)
		return;

	if (shape->GetType() == JPH::EShapeType::Compound) {
		const JPH::CompoundShape *compound = static_cast<const JPH::CompoundShape *>(shape);

		for (uint32_t i = 0; i < compound->GetNumSubShapes(); ++i) {
			const JPH::CompoundShape::SubShape &sub = compound->GetSubShape(i);

			const JPH::Vec3 childPosition = positionCOM + rotation * sub.GetPositionCOM();
			const JPH::Quat childRotation = rotation * sub.GetRotation();

			CollectTrianglesRecursive(sub.mShape.GetPtr(), childPosition, childRotation, io);
		}
		return;
	}

	CollectLeafTriangles(shape, positionCOM, rotation, io);
}

} // namespace

int32_t JPH_Shape_CollectTriangles(
	JPH_ShapeRef shape,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	JPH_Vec3 *outVertices,
	int32_t maxTriangles,
	int32_t *outTruncated) {
	if (outTruncated != nullptr)
		*outTruncated = 0;

	if (shape == nullptr || position == nullptr || rotation == nullptr ||
		outVertices == nullptr || maxTriangles <= 0)
		return 0;

	const JPH::Shape *jphShape = ToShape(shape);
	const JPH::Quat jphRotation = ToJPH(*rotation);

	const JPH::Vec3 origin(
		static_cast<float>(position->x),
		static_cast<float>(position->y),
		static_cast<float>(position->z));

	const JPH::Vec3 positionCOM = origin + jphRotation * jphShape->GetCenterOfMass();

	TriangleCollector collector{outVertices, maxTriangles};
	CollectTrianglesRecursive(jphShape, positionCOM, jphRotation, collector);

	if (outTruncated != nullptr && collector.truncated)
		*outTruncated = 1;

	return collector.written;
}

JPH_BodyCreationSettingsRef JPH_BodyCreationSettings_Create3(
	JPH_ShapeRef shape,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	int32_t motionType,
	uint32_t objectLayer) {
	if (shape == nullptr || position == nullptr || rotation == nullptr)
		return nullptr;

	return new JPH::BodyCreationSettings(
		ToShape(shape),
		ToJPH(*position),
		ToJPH(*rotation),
		ToMotionType(motionType),
		static_cast<JPH::ObjectLayer>(objectLayer));
}

void JPH_BodyCreationSettings_Destroy(JPH_BodyCreationSettingsRef settings) {
	delete ToBCS(settings);
}

void JPH_BodyCreationSettings_SetAllowSleeping(JPH_BodyCreationSettingsRef settings, int32_t allow) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mAllowSleeping = allow != 0;
}

void JPH_BodyCreationSettings_SetAllowDynamicOrKinematic(JPH_BodyCreationSettingsRef settings, int32_t allow) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mAllowDynamicOrKinematic = allow != 0;
}

void JPH_BodyCreationSettings_SetFriction(JPH_BodyCreationSettingsRef settings, float friction) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mFriction = friction;
}

void JPH_BodyCreationSettings_SetRestitution(JPH_BodyCreationSettingsRef settings, float restitution) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mRestitution = restitution;
}

void JPH_BodyCreationSettings_SetLinearDamping(JPH_BodyCreationSettingsRef settings, float damping) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mLinearDamping = damping;
}

void JPH_BodyCreationSettings_SetAngularDamping(JPH_BodyCreationSettingsRef settings, float damping) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mAngularDamping = damping;
}

void JPH_BodyCreationSettings_SetGravityFactor(JPH_BodyCreationSettingsRef settings, float factor) {
	if (settings == nullptr)
		return;

	ToBCS(settings)->mGravityFactor = factor;
}

JPH_PhysicsSystemRef JPH_PhysicsSystem_Create(const JPH_PhysicsSystemSettings *settings) {
	if (settings == nullptr || settings->broadPhaseLayerInterface == nullptr || settings->objectLayerPairFilter == nullptr || settings->objectVsBroadPhaseLayerFilter == nullptr)
		return nullptr;

	auto *system = new JPH::PhysicsSystem();

	system->Init(
		settings->maxBodies,
		settings->numBodyMutexes,
		settings->maxBodyPairs,
		settings->maxContactConstraints,
		*reinterpret_cast<BPLayerInterfaceTable *>(settings->broadPhaseLayerInterface),
		*reinterpret_cast<ObjectVsBroadPhaseLayerFilterTable *>(settings->objectVsBroadPhaseLayerFilter),
		*reinterpret_cast<ObjectLayerPairFilterTable *>(settings->objectLayerPairFilter));
	system->SetCombineFriction(CombineFriction);
	system->SetCombineRestitution(CombineRestitution);
	system->SetSimShapeFilter(&sRopeCollisionFilter);

	return system;
}

void JPH_PhysicsSystem_Destroy(JPH_PhysicsSystemRef system) {
	delete ToPhysicsSystem(system);
}

JPH_RopeRef JPH_Rope_Create(
	JPH_PhysicsSystemRef system, JPH_BodyID body0, JPH_BodyID body1,
	const JPH_RVec3 *start, const JPH_RVec3 *end, float length, float radius,
	int32_t canCollide, JPH_ObjectLayer layer) {
	if (system == nullptr || start == nullptr || end == nullptr || length <= 0.0f || radius <= 0.0f)
		return nullptr;
	auto rope = std::make_unique<Rope>();
	rope->physics = ToPhysicsSystem(system);
	rope->anchors[0] = ToBodyID(body0);
	rope->anchors[1] = ToBodyID(body1);
	rope->canCollide = canCollide != 0;
	const auto points = RopeRestPoints(ToJPH(*start), ToJPH(*end), length);
	if (!rope->Create(points, length, radius, static_cast<JPH::ObjectLayer>(layer)))
		return nullptr;
	return rope.release();
}

void JPH_Rope_Destroy(JPH_RopeRef handle) {
	delete static_cast<Rope *>(handle);
}

void JPH_Rope_Wake(JPH_RopeRef handle) {
	const auto *rope = static_cast<Rope *>(handle);
	if (rope == nullptr)
		return;
	auto &bodies = rope->physics->GetBodyInterface();
	for (uint32_t i = 0; i < rope->count; ++i)
		bodies.ActivateBody(rope->links[i].id);
}

void JPH_Rope_SetCanCollide(JPH_RopeRef handle, int32_t value) {
	auto *rope = static_cast<Rope *>(handle);
	const bool canCollide = value != 0;
	if (rope == nullptr || rope->canCollide == canCollide)
		return;
	rope->canCollide = canCollide;
	auto &bodies = rope->physics->GetBodyInterface();
	for (uint32_t i = 0; i < rope->count; ++i)
		bodies.InvalidateContactCache(rope->links[i].id);
	rope->WakeNearby();
}

uint32_t JPH_Rope_GetPoints(JPH_RopeRef handle, JPH_RVec3 *points, uint32_t capacity) {
	const auto *rope = static_cast<Rope *>(handle);
	if (rope == nullptr || points == nullptr || capacity < rope->count + 1)
		return 0;
	return rope->GetPoints(points);
}

uint32_t JPH_Rope_GetBodies(JPH_RopeRef handle, JPH_BodyID *bodies, uint32_t capacity) {
	const auto *rope = static_cast<Rope *>(handle);
	if (rope == nullptr || bodies == nullptr || capacity < rope->count)
		return 0;
	for (uint32_t i = 0; i < rope->count; ++i)
		bodies[i] = rope->links[i].id.GetIndexAndSequenceNumber();
	return rope->count;
}

uint32_t JPH_Rope_GetRestPoints(
	const JPH_RVec3 *start, const JPH_RVec3 *end, float length, JPH_RVec3 *points, uint32_t capacity) {
	if (start == nullptr || end == nullptr || points == nullptr)
		return 0;
	const auto rest = RopeRestPoints(ToJPH(*start), ToJPH(*end), length);
	if (capacity < rest.count)
		return 0;
	for (uint32_t i = 0; i < rest.count; ++i)
		points[i] = FromJPH(rest.positions[i]);
	return rest.count;
}

void JPH_PhysicsSystem_SetPhysicsSettings(
	JPH_PhysicsSystemRef system,
	const JPH_PhysicsSettings *settings) {
	if (system == nullptr || settings == nullptr)
		return;

	JPH::PhysicsSettings tuned = ToPhysicsSystem(system)->GetPhysicsSettings();
	tuned.mNumVelocitySteps = settings->numVelocitySteps;
	tuned.mNumPositionSteps = settings->numPositionSteps;
	tuned.mSpeculativeContactDistance = settings->speculativeContactDistance;
	tuned.mMinVelocityForRestitution = settings->minVelocityForRestitution;
	tuned.mTimeBeforeSleep = settings->timeBeforeSleep;
	tuned.mPointVelocitySleepThreshold = settings->pointVelocitySleepThreshold;
	tuned.mAllowSleeping = settings->allowSleeping != 0;

	ToPhysicsSystem(system)->SetPhysicsSettings(tuned);
}

JPH_BodyInterfaceRef JPH_PhysicsSystem_GetBodyInterface(JPH_PhysicsSystemRef system) {
	if (system == nullptr)
		return nullptr;

	return &ToPhysicsSystem(system)->GetBodyInterface();
}

void JPH_PhysicsSystem_SetGravity(JPH_PhysicsSystemRef system, const JPH_Vec3 *gravity) {
	if (system == nullptr || gravity == nullptr)
		return;

	ToPhysicsSystem(system)->SetGravity(ToJPH(*gravity));
}

void JPH_PhysicsSystem_Update(
	JPH_PhysicsSystemRef system,
	float deltaTime,
	int32_t collisionSteps,
	JPH_JobSystemRef jobSystem) {
	if (system == nullptr || jobSystem == nullptr || sJphTempAllocator == nullptr)
		return;

	ToPhysicsSystem(system)->Update(
		deltaTime,
		collisionSteps,
		sJphTempAllocator,
		reinterpret_cast<JPH::JobSystem *>(jobSystem));
}

void JPH_PhysicsSystem_UpdateSingleThreaded(
	JPH_PhysicsSystemRef system,
	float deltaTime,
	int32_t collisionSteps) {
	if (system == nullptr || sJphTempAllocator == nullptr)
		return;

	JPH::JobSystemSingleThreaded jobSystem(JPH::cMaxPhysicsJobs);
	ToPhysicsSystem(system)->Update(
		deltaTime,
		collisionSteps,
		sJphTempAllocator,
		&jobSystem);
}

JPH_BodyID JPH_MeshSoftBody_Create(
	JPH_PhysicsSystemRef system, const JPH_Vec3 *vertices, uint32_t vertexCount,
	const uint32_t *indices, uint32_t indexCount, const JPH_RVec3 *position,
	const JPH_Quat *rotation, JPH_ObjectLayer layer, const JPH_MeshSoftBodySettings *settings) {
	if (!system || !vertices || !indices || !position || !rotation || !settings ||
		vertexCount < 3 || indexCount < 3 || indexCount % 3 != 0)
		return JPH::BodyID().GetIndexAndSequenceNumber();

	JPH::Ref<JPH::SoftBodySharedSettings> mesh = new JPH::SoftBodySharedSettings();
	mesh->mVertices.reserve(vertexCount);
	const float inverseMass = float(vertexCount) / settings->mass;
	for (uint32_t i = 0; i < vertexCount; ++i) {
		const auto &v = vertices[i];
		mesh->mVertices.emplace_back(JPH::Float3(v.x, v.y, v.z), JPH::Float3(0, 0, 0), inverseMass);
	}
	mesh->mFaces.reserve(indexCount / 3);
	for (uint32_t i = 0; i < indexCount; i += 3) {
		const uint32_t a = indices[i], b = indices[i + 1], c = indices[i + 2];
		if (a >= vertexCount || b >= vertexCount || c >= vertexCount || a == b || b == c || c == a)
			return JPH::BodyID().GetIndexAndSequenceNumber();
		mesh->mFaces.emplace_back(a, b, c);
	}
	// Distance bending avoids angular gradients on skinny imported triangles.
	// Use distinct markers while Jolt builds and reorders the constraints.
	constexpr float bendMarker = 1.0f;
	const JPH::SoftBodySharedSettings::VertexAttributes springs(0.0f, 0.0f, bendMarker);
	mesh->CreateConstraints(&springs, 1, JPH::SoftBodySharedSettings::EBendType::Distance);
	mesh->Optimize();
	auto bendEdges = std::make_unique<std::vector<uint32_t>>();
	for (uint32_t i = 0; i < mesh->mEdgeConstraints.size(); ++i) {
		auto &edge = mesh->mEdgeConstraints[i];
		const bool bend = edge.mCompliance == bendMarker;
		if (bend) bendEdges->push_back(i);
		edge.mCompliance = bend ? settings->bendCompliance : settings->springCompliance;
	}

	JPH::SoftBodyCreationSettings creation(mesh, ToJPH(*position), ToJPH(*rotation), layer);
	creation.mUserData = reinterpret_cast<uintptr_t>(bendEdges.get());
	creation.mNumIterations = settings->iterations;
	creation.mLinearDamping = settings->linearDamping;
	creation.mPressure = settings->pressure;
	creation.mFriction = settings->friction;
	creation.mGravityFactor = settings->gravityFactor;
	creation.mVertexRadius = settings->vertexRadius;
	creation.mMakeRotationIdentity = false;
	creation.mFacesDoubleSided = true;
	const auto id = ToPhysicsSystem(system)->GetBodyInterface()
		.CreateAndAddSoftBody(creation, JPH::EActivation::Activate);
	if (!id.IsInvalid()) bendEdges.release();
	return id.GetIndexAndSequenceNumber();
}

void JPH_MeshSoftBody_Destroy(JPH_PhysicsSystemRef system, JPH_BodyID bodyID) {
	if (!system) return;
	auto &interface = ToPhysicsSystem(system)->GetBodyInterface();
	const auto id = ToBodyID(bodyID);
	auto *bendEdges = reinterpret_cast<std::vector<uint32_t> *>(interface.GetUserData(id));
	interface.RemoveBody(id);
	interface.DestroyBody(id);
	delete bendEdges;
}

int32_t JPH_MeshSoftBody_Configure(
	JPH_PhysicsSystemRef system, JPH_BodyID bodyID, const JPH_MeshSoftBodySettings *settings) {
	if (!system || !settings) return 0;
	auto *physics = ToPhysicsSystem(system);
	const auto id = ToBodyID(bodyID);
	{
		JPH::BodyLockWrite lock(physics->GetBodyLockInterface(), id);
		if (!lock.Succeeded() || !lock.GetBody().IsSoftBody()) return 0;
		auto &body = lock.GetBody();
		auto *motion = static_cast<JPH::SoftBodyMotionProperties *>(body.GetMotionProperties());
		// Each body created above owns its own constraints. Compliance changes
		// leave the optimized constraint order and rest geometry intact.
		auto *mesh = const_cast<JPH::SoftBodySharedSettings *>(motion->GetSettings());
		for (auto &edge : mesh->mEdgeConstraints) edge.mCompliance = settings->springCompliance;
		const auto *bendEdges = reinterpret_cast<const std::vector<uint32_t> *>(body.GetUserData());
		for (uint32_t index : *bendEdges) mesh->mEdgeConstraints[index].mCompliance = settings->bendCompliance;
		const float inverseMass = float(motion->GetVertices().size()) / settings->mass;
		if (motion->GetVertex(0).mInvMass != inverseMass) {
			for (auto &vertex : motion->GetVertices()) vertex.mInvMass = inverseMass;
			motion->CalculateMassAndInertia();
		}
		motion->SetNumIterations(settings->iterations);
		motion->SetLinearDamping(settings->linearDamping);
		motion->SetPressure(settings->pressure);
		motion->SetGravityFactor(settings->gravityFactor);
		motion->SetVertexRadius(settings->vertexRadius);
		body.SetFriction(settings->friction);
	}
	physics->GetBodyInterface().ActivateBody(id);
	return 1;
}

void JPH_MeshSoftBody_Freeze(JPH_PhysicsSystemRef system, JPH_BodyID bodyID) {
	if (!system) return;
	auto *physics = ToPhysicsSystem(system);
	const auto id = ToBodyID(bodyID);
	{
		JPH::BodyLockWrite lock(physics->GetBodyLockInterface(), id);
		if (!lock.Succeeded() || !lock.GetBody().IsSoftBody()) return;
		auto *motion = static_cast<JPH::SoftBodyMotionProperties *>(lock.GetBody().GetMotionProperties());
		for (auto &vertex : motion->GetVertices()) vertex.mVelocity = JPH::Vec3::sZero();
	}
	physics->GetBodyInterface().DeactivateBody(id);
}

int32_t JPH_MeshSoftBody_Read(
	JPH_PhysicsSystemRef system, JPH_BodyID bodyID, JPH_Vec3 *vertices, uint32_t vertexCount,
	JPH_RVec3 *position, JPH_Quat *rotation) {
	if (!system || !vertices || !position || !rotation) return 0;
	JPH::BodyLockRead lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ToBodyID(bodyID));
	if (!lock.Succeeded() || !lock.GetBody().IsSoftBody()) return 0;
	const auto &body = lock.GetBody();
	const auto *motion = static_cast<const JPH::SoftBodyMotionProperties *>(body.GetMotionProperties());
	if (motion->GetVertices().size() != vertexCount) return 0;
	for (uint32_t i = 0; i < vertexCount; ++i) vertices[i] = FromJPH(motion->GetVertex(i).mPosition);
	*position = FromJPH(body.GetCenterOfMassPosition());
	*rotation = FromJPH(body.GetRotation());
	return 1;
}

void JPH_MeshSoftBody_ApplyImpulse(
	JPH_PhysicsSystemRef system, JPH_BodyID bodyID, const JPH_Vec3 *impulse) {
	if (!system || !impulse) return;
	auto *physics = ToPhysicsSystem(system);
	const auto id = ToBodyID(bodyID);
	{
		JPH::BodyLockWrite lock(physics->GetBodyLockInterface(), id);
		if (!lock.Succeeded() || !lock.GetBody().IsSoftBody()) return;
		auto &body = lock.GetBody();
		auto *motion = static_cast<JPH::SoftBodyMotionProperties *>(body.GetMotionProperties());
		const auto velocity = body.GetRotation().Conjugated() * ToJPH(*impulse) * motion->GetInverseMass();
		for (auto &vertex : motion->GetVertices()) vertex.mVelocity += velocity;
	}
	physics->GetBodyInterface().ActivateBody(id);
}

// The largest eigenvector of Davenport's symmetric matrix is the rotation
// that best fits the centered rest vertices to the current vertices.
static bool mesh_soft_body_fit_rotation(const JPH::Vec3 (&covariance)[3], JPH::Quat &rotation) {
	const auto &x = covariance[0];
	const auto &y = covariance[1];
	const auto &z = covariance[2];
	const float trace = x.GetX() + y.GetY() + z.GetZ();
	JPH::Matrix<4, 4> matrix;
	matrix(0, 0) = 2 * x.GetX() - trace;
	matrix(1, 1) = 2 * y.GetY() - trace;
	matrix(2, 2) = 2 * z.GetZ() - trace;
	matrix(3, 3) = trace;
	matrix(0, 1) = matrix(1, 0) = x.GetY() + y.GetX();
	matrix(0, 2) = matrix(2, 0) = x.GetZ() + z.GetX();
	matrix(1, 2) = matrix(2, 1) = y.GetZ() + z.GetY();
	matrix(0, 3) = matrix(3, 0) = y.GetZ() - z.GetY();
	matrix(1, 3) = matrix(3, 1) = z.GetX() - x.GetZ();
	matrix(2, 3) = matrix(3, 2) = x.GetY() - y.GetX();

	auto vectors = JPH::Matrix<4, 4>::sIdentity();
	JPH::Vector<4> values;
	if (!JPH::EigenValueSymmetric(matrix, vectors, values)) return false;
	int largest = 3;
	for (int i = 0; i < 3; ++i)
		if (values[i] > values[largest]) largest = i;
	const auto &q = vectors.GetColumn(largest);
	rotation = JPH::Quat(q[0], q[1], q[2], q[3]).Normalized();
	return true;
}

void JPH_MeshSoftBody_RetainShape(
	JPH_PhysicsSystemRef system, JPH_BodyID bodyID, float strength, float deltaTime) {
	if (!system || !(strength > 0.0f && strength <= 1.0f) || !(deltaTime > 0.0f)) return;
	JPH::BodyLockWrite lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ToBodyID(bodyID));
	if (!lock.Succeeded() || !lock.GetBody().IsSoftBody() || !lock.GetBody().IsActive()) return;
	auto *motion = static_cast<JPH::SoftBodyMotionProperties *>(lock.GetBody().GetMotionProperties());
	auto &vertices = motion->GetVertices();
	const auto &rest = motion->GetSettings()->mVertices;

	JPH::Vec3 center = JPH::Vec3::sZero(), restCenter = center, meanVelocity = center;
	const float inverseCount = 1.0f / float(vertices.size());
	for (size_t i = 0; i < vertices.size(); ++i) {
		center += vertices[i].mPosition;
		meanVelocity += vertices[i].mVelocity;
		restCenter += JPH::Vec3(rest[i].mPosition);
	}
	center *= inverseCount;
	meanVelocity *= inverseCount;
	restCenter *= inverseCount;

	JPH::Vec3 covariance[3] = {JPH::Vec3::sZero(), JPH::Vec3::sZero(), JPH::Vec3::sZero()};
	JPH::Mat44 secondMoment = JPH::Mat44::sZero();
	JPH::Vec3 angularMomentum = JPH::Vec3::sZero();
	float radiusSquared = 0.0f;
	for (size_t i = 0; i < vertices.size(); ++i) {
		const JPH::Vec3 point = vertices[i].mPosition - center;
		const JPH::Vec3 restPoint = JPH::Vec3(rest[i].mPosition) - restCenter;
		for (int axis = 0; axis < 3; ++axis) covariance[axis] += point * restPoint[axis];
		secondMoment += JPH::Mat44::sOuterProduct(point, point);
		angularMomentum += point.Cross(vertices[i].mVelocity - meanVelocity);
		radiusSquared += point.LengthSq();
	}
	if (!std::isfinite(radiusSquared)) return;
	JPH::Quat rotation;
	if (!mesh_soft_body_fit_rotation(covariance, rotation)) return;

	// Dampen deformation velocity while allowing the body to translate and spin.
	JPH::Mat44 inverseInertia;
	JPH::Vec3 angularVelocity = JPH::Vec3::sZero();
	const auto inertia = JPH::Mat44::sScale(radiusSquared * 1.000001f) - secondMoment;
	if (radiusSquared > 0 && inverseInertia.SetInversed3x3(inertia))
		angularVelocity = inverseInertia.Multiply3x3(angularMomentum);

	// An implicit spring step stays bounded at high strength or long frame times.
	const float frequency = 75.0f * std::sqrt(strength);
	const float step = frequency * deltaTime;
	const float denominator = 1.0f + 1.3f * step + step * step;
	const float spring = frequency * step / denominator;
	const float damping = 1.0f - 1.0f / denominator;
	for (size_t i = 0; i < vertices.size(); ++i) {
		auto &vertex = vertices[i];
		const JPH::Vec3 point = vertex.mPosition - center;
		const JPH::Vec3 target = rotation * (JPH::Vec3(rest[i].mPosition) - restCenter);
		const JPH::Vec3 deformationVelocity = vertex.mVelocity - meanVelocity - angularVelocity.Cross(point);
		vertex.mVelocity += spring * (target - point) - damping * deformationVelocity;
	}
}

#include "soft_body_contacts.inc"

void JPH_PhysicsSystem_OptimizeBroadPhase(JPH_PhysicsSystemRef system) {
	if (system == nullptr)
		return;

	ToPhysicsSystem(system)->OptimizeBroadPhase();
}

void JPH_PhysicsSystem_SetContactListener(JPH_PhysicsSystemRef system, JPH_ContactListenerRef listener) {
	if (system == nullptr)
		return;

	ToPhysicsSystem(system)->SetContactListener(
		reinterpret_cast<JPH::ContactListener *>(listener));
}

int32_t JPH_PhysicsSystem_CastRay(
	JPH_PhysicsSystemRef system,
	const JPH_RVec3 *origin,
	const JPH_Vec3 *direction,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	JPH_RayCastResult *outResult) {
	if (system == nullptr || origin == nullptr || direction == nullptr || outResult == nullptr)
		return 0;

	JPH::PhysicsSystem *physicsSystem = ToPhysicsSystem(system);
	const JPH::RRayCast ray(ToJPH(*origin), ToJPH(*direction));
	JPH::RayCastResult hit;
	const BodyIDFilter bodyFilter(bodyIDs, bodyIDCount, filterMode);

	const bool didHit = filterMode == 0
							? physicsSystem->GetNarrowPhaseQuery().CastRay(ray, hit)
							: physicsSystem->GetNarrowPhaseQuery().CastRay(
								  ray,
								  hit,
								  JPH::BroadPhaseLayerFilter(),
								  JPH::ObjectLayerFilter(),
								  bodyFilter);
	if (!didHit)
		return 0;

	const JPH::RVec3 hitPosition = ray.GetPointOnRay(hit.mFraction);
	JPH::BodyLockRead lock(physicsSystem->GetBodyLockInterface(), hit.mBodyID);
	if (!lock.Succeeded())
		return 0;

	const JPH::Body &body = lock.GetBody();
	const JPH::RMat44 worldTransform = body.GetWorldTransform();
	const JPH::Vec3 localHitPosition(worldTransform.Inversed() * hitPosition);
	const JPH::Vec3 normal = worldTransform.Multiply3x3(
											   body.GetShape()->GetSurfaceNormal(
												   hit.mSubShapeID2,
												   localHitPosition))
								 .Normalized();

	outResult->position = FromJPH(hitPosition);
	outResult->normal = FromJPH(normal);
	outResult->bodyID = hit.mBodyID.GetIndexAndSequenceNumber();
	outResult->fraction = hit.mFraction;
	return 1;
}

extern "C" JPH_ShapeRef JPH_CapsuleShape_Create(float halfHeight, float radius, float convexRadius) {
	if (!std::isfinite(halfHeight) || !std::isfinite(radius) || halfHeight < 0.0f || radius <= 0.0f)
		return nullptr;

	JPH::CapsuleShapeSettings settings(halfHeight, radius);
	JPH::ShapeSettings::ShapeResult result = settings.Create();
	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = result.Get().GetPtr();
	shape->AddRef();
	return shape;
}

int32_t JPH_PhysicsSystem_CastShapeRotated(
	JPH_PhysicsSystemRef system,
	const JPH_RVec3 *origin,
	const JPH_Quat *rotation,
	const JPH_Vec3 *displacement,
	JPH_ShapeRef shape,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	float maxDistance,
	JPH_RayCastResult *outResult, float *outPenetrationDepth) {
	if (system == nullptr || origin == nullptr || rotation == nullptr || displacement == nullptr || shape == nullptr || outResult == nullptr)
		return 0;

	JPH::PhysicsSystem *physicsSystem = ToPhysicsSystem(system);
	const BodyIDFilter bodyFilter(bodyIDs, bodyIDCount, filterMode);
	JPH::Shape *shapePtr = static_cast<JPH::Shape *>(shape);
	JPH::RShapeCast shapeCast(shapePtr, JPH::Vec3::sReplicate(1.0f), JPH::RMat44::sRotationTranslation(ToJPH(*rotation), ToJPH(*origin)), ToJPH(*displacement));
	JPH::ShapeCastSettings settings;
	if (outPenetrationDepth != nullptr) {
		settings.mReturnDeepestPoint = true;
		settings.mBackFaceModeConvex = JPH::EBackFaceMode::CollideWithBackFaces;
	}
	JPH::ClosestHitCollisionCollector<JPH::CastShapeCollector> collector;

	if (filterMode == 0) {
		physicsSystem->GetNarrowPhaseQuery().CastShape(shapeCast, settings, JPH::RVec3::sZero(), collector);
	} else {
		physicsSystem->GetNarrowPhaseQuery().CastShape(
			shapeCast,
			settings,
			JPH::RVec3::sZero(),
			collector,
			JPH::BroadPhaseLayerFilter(),
			JPH::ObjectLayerFilter(),
			bodyFilter,
			JPH::ShapeFilter());
	}
	if (!collector.HadHit())
		return 0;

	const JPH::ShapeCastResult &hit = collector.mHit;
	outResult->fraction = hit.mFraction;
	outResult->bodyID = hit.mBodyID2.GetIndexAndSequenceNumber();
	outResult->position = FromJPH(shapeCast.GetPointOnRay(hit.mFraction));
	outResult->normal = FromJPH(hit.mPenetrationAxis);
	if (outPenetrationDepth != nullptr)
		*outPenetrationDepth = hit.mFraction <= 0.0f ? hit.mPenetrationDepth : 0.0f;
	return 1;
}

int32_t JPH_PhysicsSystem_CastShapeDetailed(
	JPH_PhysicsSystemRef system,
	const JPH_RVec3 *origin,
	const JPH_Vec3 *displacement,
	JPH_ShapeRef shape,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	float maxDistance,
	JPH_RayCastResult *outResult, float *outPenetrationDepth) {
	const JPH_Quat identity = {0.0f, 0.0f, 0.0f, 1.0f};
	return JPH_PhysicsSystem_CastShapeRotated(
		system, origin, &identity, displacement, shape, bodyIDs, bodyIDCount,
		filterMode, maxDistance, outResult, outPenetrationDepth);
}

int32_t JPH_PhysicsSystem_CastShape(
	JPH_PhysicsSystemRef system,
	const JPH_RVec3 *origin,
	const JPH_Vec3 *displacement,
	JPH_ShapeRef shape,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	float maxDistance,
	JPH_RayCastResult *outResult) {
	return JPH_PhysicsSystem_CastShapeDetailed(
		system, origin, displacement, shape, bodyIDs, bodyIDCount,
		filterMode, maxDistance, outResult, nullptr);
}

JPH_BodyRef JPH_BodyInterface_CreateBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyCreationSettingsRef settings) {
	if (bodyInterface == nullptr || settings == nullptr)
		return nullptr;

	return ToBodyInterface(bodyInterface)->CreateBody(*ToBCS(settings));
}

void JPH_BodyInterface_AddBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, int32_t activationMode) {
	if (bodyInterface == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddBody(ToBodyID(bodyID), ToActivation(activationMode));
}

void JPH_BodyInterface_DestroyBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyRef body) {
	if (bodyInterface == nullptr || body == nullptr)
		return;

	ToBodyInterface(bodyInterface)->DestroyBody(ToBody(body)->GetID());
}

void JPH_BodyInterface_RemoveAndDestroyBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return;

	ToBodyInterface(bodyInterface)->RemoveBody(ToBodyID(bodyID));
	ToBodyInterface(bodyInterface)->DestroyBody(ToBodyID(bodyID));
}

void JPH_BodyInterface_SetShape(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	JPH_ShapeRef shape,
	int32_t updateMassProperties,
	int32_t activationMode) {
	if (bodyInterface == nullptr || shape == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetShape(ToBodyID(bodyID), ToShape(shape), updateMassProperties != 0, ToActivation(activationMode));
}

void JPH_BodyInterface_SetMotionType(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	int32_t motionType,
	int32_t activationMode) {
	if (bodyInterface == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetMotionType(ToBodyID(bodyID), ToMotionType(motionType), ToActivation(activationMode));
}

void JPH_BodyInterface_SetObjectLayer(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, uint32_t layer) {
	if (bodyInterface == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetObjectLayer(ToBodyID(bodyID), static_cast<JPH::ObjectLayer>(layer));
}

void JPH_BodyInterface_ActivateBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return;

	ToBodyInterface(bodyInterface)->ActivateBody(ToBodyID(bodyID));
}

int32_t JPH_BodyInterface_IsActive(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return 0;

	return ToBodyInterface(bodyInterface)->IsActive(ToBodyID(bodyID)) ? 1 : 0;
}

int32_t JPH_BodyInterface_IsAdded(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return 0;

	return ToBodyInterface(bodyInterface)->IsAdded(ToBodyID(bodyID)) ? 1 : 0;
}

void JPH_BodyInterface_SetWeldGroup(
	JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, uint32_t groupID) {
	if (bodyInterface == nullptr)
		return;
	auto *interface = ToBodyInterface(bodyInterface);
	const JPH::BodyID id = ToBodyID(bodyID);
	const JPH::CollisionGroup group = groupID == JPH::CollisionGroup::cInvalidGroup
		? JPH::CollisionGroup()
		: JPH::CollisionGroup(sWeldGroupFilter.GetPtr(), groupID, 0);
	interface->SetCollisionGroup(id, group);
	interface->InvalidateContactCache(id);
}

void JPH_BodyInterface_SetPosition(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_RVec3 *position,
	int32_t activationMode) {
	if (bodyInterface == nullptr || position == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetPosition(ToBodyID(bodyID), ToJPH(*position), ToActivation(activationMode));
}

JPH_ConstraintRef JPH_FixedConstraint_CreateFromIDs(
	JPH_PhysicsSystemRef system,
	const JPH_FixedConstraintSettings *settings,
	JPH_BodyID bodyID1,
	JPH_BodyID bodyID2) {
	if (system == nullptr || settings == nullptr)
		return nullptr;

	const JPH::BodyID ids[2] = {ToBodyID(bodyID1), ToBodyID(bodyID2)};
	JPH::BodyLockMultiWrite lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ids, 2);

	JPH::Body *body1 = lock.GetBody(0);
	JPH::Body *body2 = lock.GetBody(1);
	if (body1 == nullptr || body2 == nullptr)
		return nullptr;

	return JPH_FixedConstraint_Create(settings, body1, body2);
}

void JPH_BodyInterface_SetPositionAndRotation(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	int32_t activationMode) {
	if (bodyInterface == nullptr || position == nullptr || rotation == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetPositionAndRotation(ToBodyID(bodyID), ToJPH(*position), ToJPH(*rotation), ToActivation(activationMode));
}

void JPH_BodyInterface_SetRotation(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_Quat *rotation,
	int32_t activationMode) {
	if (bodyInterface == nullptr || rotation == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetRotation(ToBodyID(bodyID), ToJPH(*rotation), ToActivation(activationMode));
}

void JPH_BodyInterface_SetLinearVelocity(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *velocity) {
	if (bodyInterface == nullptr || velocity == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetLinearVelocity(ToBodyID(bodyID), ToJPH(*velocity));
}

void JPH_BodyInterface_SetAngularVelocity(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *velocity) {
	if (bodyInterface == nullptr || velocity == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetAngularVelocity(ToBodyID(bodyID), ToJPH(*velocity));
}

void JPH_BodyInterface_GetPosition(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, JPH_RVec3 *outPosition) {
	if (bodyInterface == nullptr || outPosition == nullptr)
		return;

	*outPosition = FromJPH(ToBodyInterface(bodyInterface)->GetPosition(ToBodyID(bodyID)));
}

void JPH_BodyInterface_GetPositionAndRotation(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	JPH_RVec3 *outPosition,
	JPH_Quat *outRotation) {
	if (bodyInterface == nullptr || outPosition == nullptr || outRotation == nullptr)
		return;

	JPH::RVec3 position;
	JPH::Quat rotation;
	ToBodyInterface(bodyInterface)->GetPositionAndRotation(ToBodyID(bodyID), position, rotation);

	*outPosition = FromJPH(position);
	*outRotation = FromJPH(rotation);
}

void JPH_BodyInterface_GetRotation(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, JPH_Quat *outRotation) {
	if (bodyInterface == nullptr || outRotation == nullptr)
		return;

	*outRotation = FromJPH(ToBodyInterface(bodyInterface)->GetRotation(ToBodyID(bodyID)));
}

void JPH_BodyInterface_GetLinearVelocity(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, JPH_Vec3 *outVelocity) {
	if (bodyInterface == nullptr || outVelocity == nullptr)
		return;

	*outVelocity = FromJPH(ToBodyInterface(bodyInterface)->GetLinearVelocity(ToBodyID(bodyID)));
}

void JPH_BodyInterface_GetAngularVelocity(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, JPH_Vec3 *outVelocity) {
	if (bodyInterface == nullptr || outVelocity == nullptr)
		return;

	*outVelocity = FromJPH(ToBodyInterface(bodyInterface)->GetAngularVelocity(ToBodyID(bodyID)));
}

void JPH_BodyInterface_AddImpulse(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *impulse) {
	if (bodyInterface == nullptr || impulse == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddImpulse(ToBodyID(bodyID), ToJPH(*impulse));
}

void JPH_BodyInterface_AddForce(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *force) {
	if (bodyInterface == nullptr || force == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddForce(ToBodyID(bodyID), ToJPH(*force));
}

void JPH_BodyInterface_AddForce2(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_Vec3 *force,
	const JPH_RVec3 *position) {
	if (bodyInterface == nullptr || force == nullptr || position == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddForce(ToBodyID(bodyID), ToJPH(*force), ToJPH(*position));
}

void JPH_BodyInterface_AddTorque(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *torque) {
	if (bodyInterface == nullptr || torque == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddTorque(ToBodyID(bodyID), ToJPH(*torque));
}

JPH_BodyID JPH_Body_GetID(JPH_BodyRef body) {
	if (body == nullptr)
		return JPH::BodyID().GetIndexAndSequenceNumber();

	return ToBody(body)->GetID().GetIndexAndSequenceNumber();
}

JPH_MotionPropertiesRef JPH_Body_GetMotionProperties(JPH_BodyRef body) {
	if (body == nullptr)
		return nullptr;

	return ToBody(body)->GetMotionProperties();
}

void JPH_Body_SetFriction(JPH_BodyRef body, float friction) {
	if (body == nullptr)
		return;

	ToBody(body)->SetFriction(friction);
}

void JPH_MotionProperties_ScaleToMass(JPH_MotionPropertiesRef motionProperties, float mass) {
	if (motionProperties == nullptr || mass <= 0.0f)
		return;

	JPH::MotionProperties *mp = ToMotionProperties(motionProperties);

	float currentInvMass = mp->GetInverseMassUnchecked();
	if (currentInvMass <= 0.0f)
		return;

	float currentMass = 1.0f / currentInvMass;
	float scale = mass / currentMass;

	JPH::Mat44 currentInvInertia = mp->GetLocalSpaceInverseInertiaUnchecked();
	JPH::Mat44 scaledInvInertia = currentInvInertia * (1.0f / scale);

	mp->SetInverseMass(1.0f / mass);
	mp->SetInverseInertia(
		scaledInvInertia.GetDiagonal3(),
		JPH::Quat::sIdentity());
}

void JPH_ContactListener_SetExcludedPairs(JPH_ContactListenerRef listener, JPH_BodyInterfaceRef interface, const JPH_BodyID *pairs, uint32_t count) {
	if (listener && interface)
		reinterpret_cast<ManagedContactListener *>(listener)->SetExcluded(*ToBodyInterface(interface), pairs, count);
}

JPH_ContactListenerRef JPH_ContactListener_Create(void) {
	return new ManagedContactListener();
}

void JPH_ContactListener_Destroy(JPH_ContactListenerRef listener) {
	delete reinterpret_cast<ManagedContactListener *>(listener);
}

uint32_t JPH_ContactListener_PollEvents(
	JPH_ContactListenerRef listener,
	const JPH_ContactListener_Procs *procs,
	uint32_t maxEvents) {
	if (listener == nullptr || procs == nullptr)
		return 0;

	return reinterpret_cast<ManagedContactListener *>(listener)->Poll(*procs, maxEvents);
}

namespace {
inline JPH::Constraint *ToConstraint(JPH_ConstraintRef constraint) {
	return reinterpret_cast<JPH::Constraint *>(constraint);
}

inline JPH::EConstraintSpace ToConstraintSpace(int32_t space) {
	return space == 0 ? JPH::EConstraintSpace::LocalToBodyCOM : JPH::EConstraintSpace::WorldSpace;
}

inline JPH::SpringSettings ToSpringSettings(const JPH_SpringSettings &settings) {
	JPH::SpringSettings result;
	switch (settings.mode) {
	case JPH_SpringMode_StiffnessAndDamping:
		result.mMode = JPH::ESpringMode::StiffnessAndDamping;
		break;
	case JPH_SpringMode_MassNormalizedStiffnessAndDamping:
		result.mMode = JPH::ESpringMode::MassNormalizedStiffnessAndDamping;
		break;
	default:
		result.mMode = JPH::ESpringMode::FrequencyAndDamping;
		break;
	}
	result.mFrequency = settings.frequencyOrStiffness;
	result.mDamping = settings.damping;
	return result;
}

inline JPH::MotorSettings ToMotorSettings(const JPH_MotorSettings &settings) {
	JPH::MotorSettings result;
	result.mSpringSettings = ToSpringSettings(settings.springSettings);
	result.mMinForceLimit = settings.minForceLimit;
	result.mMaxForceLimit = settings.maxForceLimit;
	result.mMinTorqueLimit = settings.minTorqueLimit;
	result.mMaxTorqueLimit = settings.maxTorqueLimit;
	return result;
}

inline JPH::EMotorState ToMotorState(int32_t state) {
	if (state == 1)
		return JPH::EMotorState::Velocity;
	if (state == 2)
		return JPH::EMotorState::Position;
	if (state == 3)
		return JPH::EMotorState::PositionAndVelocity;
	return JPH::EMotorState::Off;
}
} // namespace

void JPH_PhysicsSystem_AddConstraint(JPH_PhysicsSystemRef system, JPH_ConstraintRef constraint) {
	if (system != nullptr && constraint != nullptr)
		ToPhysicsSystem(system)->AddConstraint(ToConstraint(constraint));
}

void JPH_PhysicsSystem_RemoveConstraint(JPH_PhysicsSystemRef system, JPH_ConstraintRef constraint) {
	if (system != nullptr && constraint != nullptr)
		ToPhysicsSystem(system)->RemoveConstraint(ToConstraint(constraint));
}

void JPH_FixedConstraintSettings_Init(JPH_FixedConstraintSettings *settings) {
	if (settings == nullptr)
		return;
	std::memset(settings, 0, sizeof(*settings));
	settings->base.enabled = 1;
	settings->space = 1;
	settings->axisX1 = settings->axisX2 = JPH_Vec3{1, 0, 0};
	settings->axisY1 = settings->axisY2 = JPH_Vec3{0, 1, 0};
}

JPH_ConstraintRef JPH_FixedConstraint_Create(
	const JPH_FixedConstraintSettings *settings, JPH_BodyRef body1, JPH_BodyRef body2) {
	if (settings == nullptr || body1 == nullptr || body2 == nullptr)
		return nullptr;
	JPH::FixedConstraintSettings converted;
	converted.mSpace = ToConstraintSpace(settings->space);
	converted.mAutoDetectPoint = settings->autoDetectPoint != 0;
	converted.mPoint1 = ToJPH(settings->point1);
	converted.mAxisX1 = ToJPH(settings->axisX1);
	converted.mAxisY1 = ToJPH(settings->axisY1);
	converted.mPoint2 = ToJPH(settings->point2);
	converted.mAxisX2 = ToJPH(settings->axisX2);
	converted.mAxisY2 = ToJPH(settings->axisY2);
	return converted.Create(*ToBody(body1), *ToBody(body2));
}

void JPH_DistanceConstraintSettings_Init(JPH_DistanceConstraintSettings *settings) {
	if (settings == nullptr)
		return;
	std::memset(settings, 0, sizeof(*settings));
	settings->base.enabled = 1;
	settings->space = 1;
	settings->minDistance = -1.0f;
	settings->maxDistance = -1.0f;
}

JPH_ConstraintRef JPH_DistanceConstraint_Create(
	const JPH_DistanceConstraintSettings *settings, JPH_BodyRef body1, JPH_BodyRef body2) {
	if (settings == nullptr || body1 == nullptr || body2 == nullptr)
		return nullptr;
	JPH::DistanceConstraintSettings converted;
	converted.mSpace = ToConstraintSpace(settings->space);
	converted.mPoint1 = ToJPH(settings->point1);
	converted.mPoint2 = ToJPH(settings->point2);
	converted.mMinDistance = settings->minDistance;
	converted.mMaxDistance = settings->maxDistance;
	converted.mLimitsSpringSettings = ToSpringSettings(settings->limitsSpringSettings);
	return converted.Create(*ToBody(body1), *ToBody(body2));
}

void JPH_DistanceConstraint_SetDistance(JPH_ConstraintRef constraint, float minDistance, float maxDistance) {
	if (constraint != nullptr)
		static_cast<JPH::DistanceConstraint *>(ToConstraint(constraint))->SetDistance(minDistance, maxDistance);
}

void JPH_DistanceConstraint_SetLimitsSpringSettings(
	JPH_ConstraintRef constraint, const JPH_SpringSettings *settings) {
	if (constraint != nullptr && settings != nullptr)
		static_cast<JPH::DistanceConstraint *>(ToConstraint(constraint))->SetLimitsSpringSettings(ToSpringSettings(*settings));
}

void JPH_HingeConstraintSettings_Init(JPH_HingeConstraintSettings *settings) {
	if (settings == nullptr)
		return;
	std::memset(settings, 0, sizeof(*settings));
	settings->base.enabled = 1;
	settings->space = 1;
	settings->hingeAxis1 = settings->hingeAxis2 = JPH_Vec3{0, 1, 0};
	settings->normalAxis1 = settings->normalAxis2 = JPH_Vec3{1, 0, 0};
	settings->limitsMin = -JPH::JPH_PI;
	settings->limitsMax = JPH::JPH_PI;
}

JPH_ConstraintRef JPH_HingeConstraint_Create(
	const JPH_HingeConstraintSettings *settings, JPH_BodyRef body1, JPH_BodyRef body2) {
	if (settings == nullptr || body1 == nullptr || body2 == nullptr)
		return nullptr;
	JPH::HingeConstraintSettings converted;
	converted.mSpace = ToConstraintSpace(settings->space);
	converted.mPoint1 = ToJPH(settings->point1);
	converted.mHingeAxis1 = ToJPH(settings->hingeAxis1);
	converted.mNormalAxis1 = ToJPH(settings->normalAxis1);
	converted.mPoint2 = ToJPH(settings->point2);
	converted.mHingeAxis2 = ToJPH(settings->hingeAxis2);
	converted.mNormalAxis2 = ToJPH(settings->normalAxis2);
	converted.mLimitsMin = settings->limitsMin;
	converted.mLimitsMax = settings->limitsMax;
	converted.mLimitsSpringSettings = ToSpringSettings(settings->limitsSpringSettings);
	converted.mMaxFrictionTorque = settings->maxFrictionTorque;
	converted.mMotorSettings = ToMotorSettings(settings->motorSettings);
	return converted.Create(*ToBody(body1), *ToBody(body2));
}

void JPH_HingeConstraint_SetMotorState(JPH_ConstraintRef constraint, int32_t state) {
	if (constraint != nullptr)
		static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->SetMotorState(ToMotorState(state));
}
void JPH_HingeConstraint_SetTargetAngularVelocity(JPH_ConstraintRef constraint, float velocity) {
	if (constraint != nullptr)
		static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->SetTargetAngularVelocity(velocity);
}
void JPH_HingeConstraint_SetTargetAngle(JPH_ConstraintRef constraint, float angle) {
	if (constraint != nullptr)
		static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->SetTargetAngle(angle);
}
float JPH_HingeConstraint_GetCurrentAngle(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->GetCurrentAngle() : 0.0f;
}
void JPH_HingeConstraint_SetLimits(JPH_ConstraintRef constraint, float minAngle, float maxAngle) {
	if (constraint != nullptr)
		static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->SetLimits(minAngle, maxAngle);
}
void JPH_HingeConstraint_SetMotorSettings(JPH_ConstraintRef constraint, const JPH_MotorSettings *settings) {
	if (constraint != nullptr && settings != nullptr)
		static_cast<JPH::HingeConstraint *>(ToConstraint(constraint))->GetMotorSettings() = ToMotorSettings(*settings);
}

void JPH_SliderConstraintSettings_Init(JPH_SliderConstraintSettings *settings) {
	if (settings == nullptr)
		return;
	std::memset(settings, 0, sizeof(*settings));
	settings->base.enabled = 1;
	settings->space = 1;
	settings->sliderAxis1 = settings->sliderAxis2 = JPH_Vec3{1, 0, 0};
	settings->normalAxis1 = settings->normalAxis2 = JPH_Vec3{0, 1, 0};
	settings->limitsMin = -FLT_MAX;
	settings->limitsMax = FLT_MAX;
}

JPH_ConstraintRef JPH_SliderConstraint_Create(
	const JPH_SliderConstraintSettings *settings, JPH_BodyRef body1, JPH_BodyRef body2) {
	if (settings == nullptr || body1 == nullptr || body2 == nullptr)
		return nullptr;
	JPH::SliderConstraintSettings converted;
	converted.mSpace = ToConstraintSpace(settings->space);
	converted.mAutoDetectPoint = settings->autoDetectPoint != 0;
	converted.mPoint1 = ToJPH(settings->point1);
	converted.mSliderAxis1 = ToJPH(settings->sliderAxis1);
	converted.mNormalAxis1 = ToJPH(settings->normalAxis1);
	converted.mPoint2 = ToJPH(settings->point2);
	converted.mSliderAxis2 = ToJPH(settings->sliderAxis2);
	converted.mNormalAxis2 = ToJPH(settings->normalAxis2);
	converted.mLimitsMin = settings->limitsMin;
	converted.mLimitsMax = settings->limitsMax;
	converted.mLimitsSpringSettings = ToSpringSettings(settings->limitsSpringSettings);
	converted.mMaxFrictionForce = settings->maxFrictionForce;
	converted.mMotorSettings = ToMotorSettings(settings->motorSettings);
	return converted.Create(*ToBody(body1), *ToBody(body2));
}

void JPH_SliderConstraint_SetLimits(JPH_ConstraintRef constraint, float minDistance, float maxDistance) {
	if (constraint != nullptr)
		static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->SetLimits(minDistance, maxDistance);
}
void JPH_SliderConstraint_SetMotorSettings(JPH_ConstraintRef constraint, const JPH_MotorSettings *settings) {
	if (constraint != nullptr && settings != nullptr)
		static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->GetMotorSettings() = ToMotorSettings(*settings);
}
void JPH_SliderConstraint_SetMotorState(JPH_ConstraintRef constraint, int32_t state) {
	if (constraint != nullptr)
		static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->SetMotorState(ToMotorState(state));
}
void JPH_SliderConstraint_SetTargetVelocity(JPH_ConstraintRef constraint, float velocity) {
	if (constraint != nullptr)
		static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->SetTargetVelocity(velocity);
}
void JPH_SliderConstraint_SetTargetPosition(JPH_ConstraintRef constraint, float position) {
	if (constraint != nullptr)
		static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->SetTargetPosition(position);
}
float JPH_SliderConstraint_GetCurrentPosition(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<JPH::SliderConstraint *>(ToConstraint(constraint))->GetCurrentPosition() : 0.0f;
}

void JPH_SixDOFConstraintSettings_Init(JPH_SixDOFConstraintSettings *settings) {
	if (settings == nullptr)
		return;
	std::memset(settings, 0, sizeof(*settings));
	settings->base.enabled = 1;
	settings->space = 1;
	settings->axisX1 = settings->axisX2 = JPH_Vec3{1, 0, 0};
	settings->axisY1 = settings->axisY2 = JPH_Vec3{0, 1, 0};
	for (uint32_t axis = 0; axis < 6; ++axis) {
		settings->limitMin[axis] = -FLT_MAX;
		settings->limitMax[axis] = FLT_MAX;
	}
}

void JPH_SixDOFConstraintSettings_MakeFixedAxis(JPH_SixDOFConstraintSettings *settings, uint32_t axis) {
	if (settings != nullptr && axis < 6) {
		settings->limitMin[axis] = FLT_MAX;
		settings->limitMax[axis] = -FLT_MAX;
	}
}
void JPH_SixDOFConstraintSettings_MakeFreeAxis(JPH_SixDOFConstraintSettings *settings, uint32_t axis) {
	if (settings != nullptr && axis < 6) {
		settings->limitMin[axis] = -FLT_MAX;
		settings->limitMax[axis] = FLT_MAX;
	}
}
void JPH_SixDOFConstraintSettings_SetLimitedAxis(
	JPH_SixDOFConstraintSettings *settings, uint32_t axis, float minValue, float maxValue) {
	if (settings != nullptr && axis < 6) {
		settings->limitMin[axis] = minValue;
		settings->limitMax[axis] = maxValue;
	}
}
void JPH_SixDOFConstraintSettings_SetLimitsSpringSettings(
	JPH_SixDOFConstraintSettings *settings, uint32_t axis, const JPH_SpringSettings *spring) {
	if (settings != nullptr && spring != nullptr && axis < 3)
		settings->limitsSpringSettings[axis] = *spring;
}

JPH_ConstraintRef JPH_SixDOFConstraint_Create(
	const JPH_SixDOFConstraintSettings *settings, JPH_BodyRef body1, JPH_BodyRef body2) {
	if (settings == nullptr || body1 == nullptr || body2 == nullptr)
		return nullptr;
	JPH::SixDOFConstraintSettings converted;
	converted.mSpace = ToConstraintSpace(settings->space);
	converted.mPosition1 = ToJPH(settings->position1);
	converted.mAxisX1 = ToJPH(settings->axisX1);
	converted.mAxisY1 = ToJPH(settings->axisY1);
	converted.mPosition2 = ToJPH(settings->position2);
	converted.mAxisX2 = ToJPH(settings->axisX2);
	converted.mAxisY2 = ToJPH(settings->axisY2);
	converted.mSwingType = settings->swingType == 0 ? JPH::ESwingType::Cone : JPH::ESwingType::Pyramid;
	for (uint32_t axis = 0; axis < 6; ++axis) {
		converted.mMaxFriction[axis] = settings->maxFriction[axis];
		converted.mLimitMin[axis] = settings->limitMin[axis];
		converted.mLimitMax[axis] = settings->limitMax[axis];
		converted.mMotorSettings[axis] = ToMotorSettings(settings->motorSettings[axis]);
		if (axis < 3)
			converted.mLimitsSpringSettings[axis] = ToSpringSettings(settings->limitsSpringSettings[axis]);
	}
	return converted.Create(*ToBody(body1), *ToBody(body2));
}

namespace {

JPH_ShapeRef FinishShape(const JPH::ShapeSettings::ShapeResult &result) {
	if (result.HasError())
		return nullptr;

	JPH::Shape *shape = const_cast<JPH::Shape *>(result.Get().GetPtr());
	shape->AddRef();
	return shape;
}

template <class TSettings>
JPH_ConstraintRef CreateConstraintFromIDs(
	JPH_PhysicsSystemRef system,
	const TSettings *settings,
	JPH_BodyID bodyID1,
	JPH_BodyID bodyID2,
	JPH_ConstraintRef (*create)(const TSettings *, JPH_BodyRef, JPH_BodyRef)) {
	if (system == nullptr || settings == nullptr)
		return nullptr;

	const JPH::BodyID ids[2] = {ToBodyID(bodyID1), ToBodyID(bodyID2)};
	JPH::BodyLockMultiWrite lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ids, 2);

	JPH::Body *body1 = lock.GetBody(0);
	JPH::Body *body2 = lock.GetBody(1);
	if (body1 == nullptr || body2 == nullptr)
		return nullptr;

	return create(settings, body1, body2);
}

inline JPH::EMotionType MotionTypeFromJPH(JPH::EMotionType type) { return type; }

bool FillRayResult(
	JPH::PhysicsSystem *physicsSystem,
	const JPH::RRayCast &ray,
	const JPH::RayCastResult &hit,
	JPH_RayCastResult &out) {
	const JPH::RVec3 hitPosition = ray.GetPointOnRay(hit.mFraction);
	JPH::BodyLockRead lock(physicsSystem->GetBodyLockInterface(), hit.mBodyID);
	if (!lock.Succeeded())
		return false;

	const JPH::Body &body = lock.GetBody();
	const JPH::RMat44 worldTransform = body.GetWorldTransform();
	const JPH::Vec3 localHitPosition(worldTransform.Inversed() * hitPosition);
	const JPH::Vec3 normal = worldTransform.Multiply3x3(
											   body.GetShape()->GetSurfaceNormal(hit.mSubShapeID2, localHitPosition))
								 .Normalized();

	out.position = FromJPH(hitPosition);
	out.normal = FromJPH(normal);
	out.bodyID = hit.mBodyID.GetIndexAndSequenceNumber();
	out.fraction = hit.mFraction;
	return true;
}

} // namespace

void JPH_Constraint_AddRef(JPH_ConstraintRef constraint) {
	if (constraint != nullptr)
		ToConstraint(constraint)->AddRef();
}

void JPH_Constraint_Destroy(JPH_ConstraintRef constraint) {
	if (constraint == nullptr)
		return;

	JPH::Constraint *c = ToConstraint(constraint);

	if (c->GetRefCount() == 0)
		delete c;
	else
		c->Release();
}

void JPH_Constraint_ApplyBaseSettings(JPH_ConstraintRef constraint, const JPH_ConstraintSettings *settings) {
	if (constraint == nullptr || settings == nullptr)
		return;

	JPH::Constraint *c = ToConstraint(constraint);
	c->SetEnabled(settings->enabled != 0);
	c->SetConstraintPriority(settings->priority);
	c->SetNumVelocityStepsOverride(settings->numVelocityStepsOverride);
	c->SetNumPositionStepsOverride(settings->numPositionStepsOverride);
	c->SetUserData(settings->userData);
}

void JPH_Constraint_SetEnabled(JPH_ConstraintRef constraint, int32_t enabled) {
	if (constraint != nullptr)
		ToConstraint(constraint)->SetEnabled(enabled != 0);
}

int32_t JPH_Constraint_GetEnabled(JPH_ConstraintRef constraint) {
	return constraint != nullptr && ToConstraint(constraint)->GetEnabled() ? 1 : 0;
}

void JPH_Constraint_SetUserData(JPH_ConstraintRef constraint, uint64_t userData) {
	if (constraint != nullptr)
		ToConstraint(constraint)->SetUserData(userData);
}

uint64_t JPH_Constraint_GetUserData(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<uint64_t>(ToConstraint(constraint)->GetUserData()) : 0;
}

int32_t JPH_Constraint_GetType(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<int32_t>(ToConstraint(constraint)->GetType()) : -1;
}

int32_t JPH_Constraint_GetSubType(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<int32_t>(ToConstraint(constraint)->GetSubType()) : -1;
}

int32_t JPH_Constraint_GetBodyIDs(JPH_ConstraintRef constraint, JPH_BodyID *outBody1, JPH_BodyID *outBody2) {
	if (constraint == nullptr)
		return 0;

	JPH::Constraint *c = ToConstraint(constraint);
	if (c->GetType() != JPH::EConstraintType::TwoBodyConstraint)
		return 0;

	JPH::TwoBodyConstraint *two = static_cast<JPH::TwoBodyConstraint *>(c);
	if (outBody1 != nullptr)
		*outBody1 = two->GetBody1()->GetID().GetIndexAndSequenceNumber();
	if (outBody2 != nullptr)
		*outBody2 = two->GetBody2()->GetID().GetIndexAndSequenceNumber();
	return 1;
}

void JPH_PhysicsSystem_AddConstraints(
	JPH_PhysicsSystemRef system, const JPH_ConstraintRef *constraints, uint32_t count) {
	if (system == nullptr || constraints == nullptr || count == 0)
		return;

	std::vector<JPH::Constraint *> list;
	list.reserve(count);
	for (uint32_t i = 0; i < count; ++i)
		if (constraints[i] != nullptr)
			list.push_back(ToConstraint(constraints[i]));

	if (!list.empty())
		ToPhysicsSystem(system)->AddConstraints(list.data(), static_cast<int>(list.size()));
}

void JPH_PhysicsSystem_RemoveConstraints(
	JPH_PhysicsSystemRef system, const JPH_ConstraintRef *constraints, uint32_t count) {
	if (system == nullptr || constraints == nullptr || count == 0)
		return;

	std::vector<JPH::Constraint *> list;
	list.reserve(count);
	for (uint32_t i = 0; i < count; ++i)
		if (constraints[i] != nullptr)
			list.push_back(ToConstraint(constraints[i]));

	if (!list.empty())
		ToPhysicsSystem(system)->RemoveConstraints(list.data(), static_cast<int>(list.size()));
}

JPH_ConstraintRef JPH_DistanceConstraint_CreateFromIDs(
	JPH_PhysicsSystemRef system, const JPH_DistanceConstraintSettings *settings, JPH_BodyID bodyID1, JPH_BodyID bodyID2) {
	return CreateConstraintFromIDs(system, settings, bodyID1, bodyID2, &JPH_DistanceConstraint_Create);
}

JPH_ConstraintRef JPH_HingeConstraint_CreateFromIDs(
	JPH_PhysicsSystemRef system, const JPH_HingeConstraintSettings *settings, JPH_BodyID bodyID1, JPH_BodyID bodyID2) {
	return CreateConstraintFromIDs(system, settings, bodyID1, bodyID2, &JPH_HingeConstraint_Create);
}

JPH_ConstraintRef JPH_SliderConstraint_CreateFromIDs(
	JPH_PhysicsSystemRef system, const JPH_SliderConstraintSettings *settings, JPH_BodyID bodyID1, JPH_BodyID bodyID2) {
	return CreateConstraintFromIDs(system, settings, bodyID1, bodyID2, &JPH_SliderConstraint_Create);
}

JPH_ConstraintRef JPH_SixDOFConstraint_CreateFromIDs(
	JPH_PhysicsSystemRef system, const JPH_SixDOFConstraintSettings *settings, JPH_BodyID bodyID1, JPH_BodyID bodyID2) {
	return CreateConstraintFromIDs(system, settings, bodyID1, bodyID2, &JPH_SixDOFConstraint_Create);
}

#define JPH_AS_DISTANCE(c) static_cast<JPH::DistanceConstraint *>(ToConstraint(c))
#define JPH_AS_HINGE(c) static_cast<JPH::HingeConstraint *>(ToConstraint(c))
#define JPH_AS_SLIDER(c) static_cast<JPH::SliderConstraint *>(ToConstraint(c))
#define JPH_AS_SIXDOF(c) static_cast<JPH::SixDOFConstraint *>(ToConstraint(c))

float JPH_DistanceConstraint_GetMinDistance(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_DISTANCE(constraint)->GetMinDistance() : 0.0f;
}

float JPH_DistanceConstraint_GetMaxDistance(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_DISTANCE(constraint)->GetMaxDistance() : 0.0f;
}

float JPH_HingeConstraint_GetLimitsMin(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_HINGE(constraint)->GetLimitsMin() : 0.0f;
}

float JPH_HingeConstraint_GetLimitsMax(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_HINGE(constraint)->GetLimitsMax() : 0.0f;
}

JPH_MotorState JPH_HingeConstraint_GetMotorState(JPH_ConstraintRef constraint) {

	return constraint != nullptr ? static_cast<JPH_MotorState>(JPH_AS_HINGE(constraint)->GetMotorState()) : 0;
}

float JPH_HingeConstraint_GetTargetAngle(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_HINGE(constraint)->GetTargetAngle() : 0.0f;
}

float JPH_HingeConstraint_GetTargetAngularVelocity(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_HINGE(constraint)->GetTargetAngularVelocity() : 0.0f;
}

void JPH_HingeConstraint_SetMaxFrictionTorque(JPH_ConstraintRef constraint, float torque) {
	if (constraint != nullptr)
		JPH_AS_HINGE(constraint)->SetMaxFrictionTorque(torque);
}

float JPH_HingeConstraint_GetMaxFrictionTorque(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_HINGE(constraint)->GetMaxFrictionTorque() : 0.0f;
}

float JPH_SliderConstraint_GetLimitsMin(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_SLIDER(constraint)->GetLimitsMin() : 0.0f;
}

float JPH_SliderConstraint_GetLimitsMax(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_SLIDER(constraint)->GetLimitsMax() : 0.0f;
}

JPH_MotorState JPH_SliderConstraint_GetMotorState(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? static_cast<JPH_MotorState>(JPH_AS_SLIDER(constraint)->GetMotorState()) : 0;
}

float JPH_SliderConstraint_GetTargetVelocity(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_SLIDER(constraint)->GetTargetVelocity() : 0.0f;
}

float JPH_SliderConstraint_GetTargetPosition(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_SLIDER(constraint)->GetTargetPosition() : 0.0f;
}

void JPH_SliderConstraint_SetMaxFrictionForce(JPH_ConstraintRef constraint, float force) {
	if (constraint != nullptr)
		JPH_AS_SLIDER(constraint)->SetMaxFrictionForce(force);
}

float JPH_SliderConstraint_GetMaxFrictionForce(JPH_ConstraintRef constraint) {
	return constraint != nullptr ? JPH_AS_SLIDER(constraint)->GetMaxFrictionForce() : 0.0f;
}

void JPH_SixDOFConstraint_SetTranslationLimits(
	JPH_ConstraintRef constraint, const JPH_Vec3 *minLimit, const JPH_Vec3 *maxLimit) {
	if (constraint != nullptr && minLimit != nullptr && maxLimit != nullptr)
		JPH_AS_SIXDOF(constraint)->SetTranslationLimits(ToJPH(*minLimit), ToJPH(*maxLimit));
}

void JPH_SixDOFConstraint_SetRotationLimits(
	JPH_ConstraintRef constraint, const JPH_Vec3 *minLimit, const JPH_Vec3 *maxLimit) {
	if (constraint != nullptr && minLimit != nullptr && maxLimit != nullptr)
		JPH_AS_SIXDOF(constraint)->SetRotationLimits(ToJPH(*minLimit), ToJPH(*maxLimit));
}

void JPH_SixDOFConstraint_SetMaxFriction(JPH_ConstraintRef constraint, JPH_SixDOFAxis axis, float friction) {
	if (constraint != nullptr && axis < 6)
		JPH_AS_SIXDOF(constraint)->SetMaxFriction(static_cast<JPH::SixDOFConstraintSettings::EAxis>(axis), friction);
}

void JPH_SixDOFConstraint_SetMotorState(JPH_ConstraintRef constraint, JPH_SixDOFAxis axis, JPH_MotorState state) {
	if (constraint != nullptr && axis < 6)
		JPH_AS_SIXDOF(constraint)->SetMotorState(static_cast<JPH::SixDOFConstraintSettings::EAxis>(axis), ToMotorState(state));
}

void JPH_SixDOFConstraint_SetMotorSettings(
	JPH_ConstraintRef constraint, JPH_SixDOFAxis axis, const JPH_MotorSettings *settings) {
	if (constraint != nullptr && settings != nullptr && axis < 6)
		JPH_AS_SIXDOF(constraint)->GetMotorSettings(static_cast<JPH::SixDOFConstraintSettings::EAxis>(axis)) = ToMotorSettings(*settings);
}

void JPH_SixDOFConstraint_SetTargetVelocityCS(JPH_ConstraintRef constraint, const JPH_Vec3 *velocity) {
	if (constraint != nullptr && velocity != nullptr)
		JPH_AS_SIXDOF(constraint)->SetTargetVelocityCS(ToJPH(*velocity));
}

void JPH_SixDOFConstraint_SetTargetAngularVelocityCS(JPH_ConstraintRef constraint, const JPH_Vec3 *velocity) {
	if (constraint != nullptr && velocity != nullptr)
		JPH_AS_SIXDOF(constraint)->SetTargetAngularVelocityCS(ToJPH(*velocity));
}

void JPH_SixDOFConstraint_SetTargetPositionCS(JPH_ConstraintRef constraint, const JPH_Vec3 *position) {
	if (constraint != nullptr && position != nullptr)
		JPH_AS_SIXDOF(constraint)->SetTargetPositionCS(ToJPH(*position));
}

void JPH_SixDOFConstraint_SetTargetOrientationCS(JPH_ConstraintRef constraint, const JPH_Quat *orientation) {
	if (constraint != nullptr && orientation != nullptr)
		JPH_AS_SIXDOF(constraint)->SetTargetOrientationCS(ToJPH(*orientation));
}

#undef JPH_AS_DISTANCE
#undef JPH_AS_HINGE
#undef JPH_AS_SLIDER
#undef JPH_AS_SIXDOF

JPH_ShapeRef JPH_ScaledShape_Create(JPH_ShapeRef shape, const JPH_Vec3 *scale) {
	if (shape == nullptr || scale == nullptr)
		return nullptr;

	JPH::ScaledShapeSettings settings(ToShape(shape), ToJPH(*scale));
	return FinishShape(settings.Create());
}

JPH_ShapeRef JPH_RotatedTranslatedShape_Create(
	JPH_ShapeRef shape, const JPH_Vec3 *position, const JPH_Quat *rotation) {
	if (shape == nullptr || position == nullptr || rotation == nullptr)
		return nullptr;

	JPH::RotatedTranslatedShapeSettings settings(ToJPH(*position), ToJPH(*rotation), ToShape(shape));
	return FinishShape(settings.Create());
}

JPH_ShapeRef JPH_OffsetCenterOfMassShape_Create(JPH_ShapeRef shape, const JPH_Vec3 *offset) {
	if (shape == nullptr || offset == nullptr)
		return nullptr;

	JPH::OffsetCenterOfMassShapeSettings settings(ToJPH(*offset), ToShape(shape));
	return FinishShape(settings.Create());
}

JPH_ShapeRef JPH_StaticCompoundShape_Create(
	const JPH_ShapeRef *shapes,
	const JPH_Vec3 *positions,
	const JPH_Quat *rotations,
	uint32_t count) {
	if (shapes == nullptr || positions == nullptr || rotations == nullptr || count == 0)
		return nullptr;

	JPH::StaticCompoundShapeSettings settings;
	for (uint32_t i = 0; i < count; ++i) {
		if (shapes[i] == nullptr)
			return nullptr;
		settings.AddShape(ToJPH(positions[i]), ToJPH(rotations[i]), ToShape(shapes[i]));
	}
	return FinishShape(settings.Create());
}

void JPH_Shape_GetLocalBounds(JPH_ShapeRef shape, JPH_Vec3 *outMin, JPH_Vec3 *outMax) {
	if (shape == nullptr)
		return;

	const JPH::AABox bounds = ToShape(shape)->GetLocalBounds();
	if (outMin != nullptr)
		*outMin = FromJPH(bounds.mMin);
	if (outMax != nullptr)
		*outMax = FromJPH(bounds.mMax);
}

void JPH_Shape_GetCenterOfMass(JPH_ShapeRef shape, JPH_Vec3 *outCenterOfMass) {
	if (shape == nullptr || outCenterOfMass == nullptr)
		return;

	*outCenterOfMass = FromJPH(ToShape(shape)->GetCenterOfMass());
}

float JPH_Shape_GetVolume(JPH_ShapeRef shape) {
	return shape != nullptr ? ToShape(shape)->GetVolume() : 0.0f;
}

float JPH_Shape_GetInnerRadius(JPH_ShapeRef shape) {
	return shape != nullptr ? ToShape(shape)->GetInnerRadius() : 0.0f;
}

int32_t JPH_Shape_GetType(JPH_ShapeRef shape) {
	return shape != nullptr ? static_cast<int32_t>(ToShape(shape)->GetType()) : -1;
}

void JPH_BodyCreationSettings_SetIsSensor(JPH_BodyCreationSettingsRef settings, int32_t isSensor) {
	if (settings != nullptr)
		ToBCS(settings)->mIsSensor = isSensor != 0;
}

void JPH_BodyCreationSettings_SetUserData(JPH_BodyCreationSettingsRef settings, uint64_t userData) {
	if (settings != nullptr)
		ToBCS(settings)->mUserData = userData;
}

void JPH_BodyCreationSettings_SetMotionQuality(JPH_BodyCreationSettingsRef settings, int32_t quality) {
	if (settings != nullptr)
		ToBCS(settings)->mMotionQuality =
			quality == 1 ? JPH::EMotionQuality::LinearCast : JPH::EMotionQuality::Discrete;
}

void JPH_BodyCreationSettings_SetMaxLinearVelocity(JPH_BodyCreationSettingsRef settings, float maxVelocity) {
	if (settings != nullptr)
		ToBCS(settings)->mMaxLinearVelocity = maxVelocity;
}

void JPH_BodyCreationSettings_SetMaxAngularVelocity(JPH_BodyCreationSettingsRef settings, float maxVelocity) {
	if (settings != nullptr)
		ToBCS(settings)->mMaxAngularVelocity = maxVelocity;
}

void JPH_BodyCreationSettings_SetMass(JPH_BodyCreationSettingsRef settings, float mass) {
	if (settings == nullptr || mass <= 0.0f)
		return;

	JPH::BodyCreationSettings *bcs = ToBCS(settings);
	bcs->mOverrideMassProperties = JPH::EOverrideMassProperties::CalculateInertia;
	bcs->mMassPropertiesOverride.mMass = mass;
}

void JPH_BodyCreationSettings_SetMaterialProperties(
	JPH_BodyCreationSettingsRef settings, float density, float friction, float restitution,
	float frictionWeight, float restitutionWeight) {
	if (settings == nullptr)
		return;

	auto *creation = ToBCS(settings);
	creation->mFriction = friction;
	creation->mRestitution = restitution;
	creation->mUserData = PackMaterialWeights(frictionWeight, restitutionWeight);
	if (creation->HasMassProperties()) {
		const float mass = density * creation->GetShape()->GetVolume();
		if (std::isfinite(mass))
			JPH_BodyCreationSettings_SetMass(settings, mass);
	}
}

void JPH_BodyCreationSettings_SetAllowedDOFs(JPH_BodyCreationSettingsRef settings, uint32_t dofs) {
	if (settings != nullptr)
		ToBCS(settings)->mAllowedDOFs = static_cast<JPH::EAllowedDOFs>(dofs & 0x3f);
}

void JPH_BodyCreationSettings_SetCollideKinematicVsNonDynamic(JPH_BodyCreationSettingsRef settings, int32_t allow) {
	if (settings != nullptr)
		ToBCS(settings)->mCollideKinematicVsNonDynamic = allow != 0;
}

void JPH_BodyCreationSettings_SetUseManifoldReduction(JPH_BodyCreationSettingsRef settings, int32_t use) {
	if (settings != nullptr)
		ToBCS(settings)->mUseManifoldReduction = use != 0;
}

void JPH_BodyCreationSettings_SetEnhancedInternalEdgeRemoval(JPH_BodyCreationSettingsRef settings, int32_t enable) {
	if (settings != nullptr)
		ToBCS(settings)->mEnhancedInternalEdgeRemoval = enable != 0;
}

void JPH_BodyInterface_RemoveBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->RemoveBody(ToBodyID(bodyID));
}

void JPH_BodyInterface_DeactivateBody(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->DeactivateBody(ToBodyID(bodyID));
}

void JPH_BodyInterface_SetFriction(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, float friction) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->SetFriction(ToBodyID(bodyID), friction);
}

float JPH_BodyInterface_GetFriction(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	return bodyInterface != nullptr ? ToBodyInterface(bodyInterface)->GetFriction(ToBodyID(bodyID)) : 0.0f;
}

void JPH_BodyInterface_SetRestitution(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, float restitution) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->SetRestitution(ToBodyID(bodyID), restitution);
}

float JPH_BodyInterface_GetRestitution(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	return bodyInterface != nullptr ? ToBodyInterface(bodyInterface)->GetRestitution(ToBodyID(bodyID)) : 0.0f;
}

void JPH_BodyInterface_SetGravityFactor(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, float factor) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->SetGravityFactor(ToBodyID(bodyID), factor);
}

void JPH_BodyInterface_SetMotionQuality(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, int32_t quality) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->SetMotionQuality(
			ToBodyID(bodyID),
			quality == 1 ? JPH::EMotionQuality::LinearCast : JPH::EMotionQuality::Discrete);
}

float JPH_BodyInterface_GetGravityFactor(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	return bodyInterface != nullptr ? ToBodyInterface(bodyInterface)->GetGravityFactor(ToBodyID(bodyID)) : 1.0f;
}

JPH_ObjectLayer JPH_BodyInterface_GetObjectLayer(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	return bodyInterface != nullptr
			   ? static_cast<JPH_ObjectLayer>(ToBodyInterface(bodyInterface)->GetObjectLayer(ToBodyID(bodyID)))
			   : 0;
}

JPH_MotionType JPH_BodyInterface_GetMotionType(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return JPH_MotionType_Static;

	switch (ToBodyInterface(bodyInterface)->GetMotionType(ToBodyID(bodyID))) {
	case JPH::EMotionType::Static:
		return JPH_MotionType_Static;
	case JPH::EMotionType::Kinematic:
		return JPH_MotionType_Kinematic;
	default:
		return JPH_MotionType_Dynamic;
	}
}

void JPH_BodyInterface_SetUserData(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, uint64_t userData) {
	if (bodyInterface != nullptr)
		ToBodyInterface(bodyInterface)->SetUserData(ToBodyID(bodyID), userData);
}

uint64_t JPH_BodyInterface_GetUserData(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	return bodyInterface != nullptr
			   ? static_cast<uint64_t>(ToBodyInterface(bodyInterface)->GetUserData(ToBodyID(bodyID)))
			   : 0;
}

JPH_ShapeRef JPH_BodyInterface_GetShape(JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID) {
	if (bodyInterface == nullptr)
		return nullptr;

	JPH::RefConst<JPH::Shape> shape = ToBodyInterface(bodyInterface)->GetShape(ToBodyID(bodyID));
	return const_cast<JPH::Shape *>(shape.GetPtr());
}

void JPH_BodyInterface_GetCenterOfMassPosition(
	JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, JPH_RVec3 *outPosition) {
	if (bodyInterface == nullptr || outPosition == nullptr)
		return;

	*outPosition = FromJPH(ToBodyInterface(bodyInterface)->GetCenterOfMassPosition(ToBodyID(bodyID)));
}

void JPH_BodyInterface_SetLinearAndAngularVelocity(
	JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *linear, const JPH_Vec3 *angular) {
	if (bodyInterface == nullptr || linear == nullptr || angular == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetLinearAndAngularVelocity(ToBodyID(bodyID), ToJPH(*linear), ToJPH(*angular));
}

void JPH_BodyInterface_SetPositionRotationAndVelocity(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	const JPH_Vec3 *linearVelocity,
	const JPH_Vec3 *angularVelocity) {
	if (bodyInterface == nullptr || position == nullptr || rotation == nullptr || linearVelocity == nullptr || angularVelocity == nullptr)
		return;

	ToBodyInterface(bodyInterface)->SetPositionRotationAndVelocity(ToBodyID(bodyID), ToJPH(*position), ToJPH(*rotation), ToJPH(*linearVelocity), ToJPH(*angularVelocity));
}

void JPH_BodyInterface_MoveKinematic(
	JPH_BodyInterfaceRef bodyInterface,
	JPH_BodyID bodyID,
	const JPH_RVec3 *targetPosition,
	const JPH_Quat *targetRotation,
	float deltaTime) {
	if (bodyInterface == nullptr || targetPosition == nullptr || targetRotation == nullptr || deltaTime <= 0.0f)
		return;

	ToBodyInterface(bodyInterface)->MoveKinematic(ToBodyID(bodyID), ToJPH(*targetPosition), ToJPH(*targetRotation), deltaTime);
}

void JPH_BodyInterface_AddImpulse2(
	JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *impulse, const JPH_RVec3 *position) {
	if (bodyInterface == nullptr || impulse == nullptr || position == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddImpulse(ToBodyID(bodyID), ToJPH(*impulse), ToJPH(*position));
}

void JPH_BodyInterface_AddAngularImpulse(
	JPH_BodyInterfaceRef bodyInterface, JPH_BodyID bodyID, const JPH_Vec3 *angularImpulse) {
	if (bodyInterface == nullptr || angularImpulse == nullptr)
		return;

	ToBodyInterface(bodyInterface)->AddAngularImpulse(ToBodyID(bodyID), ToJPH(*angularImpulse));
}

void JPH_PhysicsSystem_SetBodyIsSensor(JPH_PhysicsSystemRef system, JPH_BodyID bodyID, int32_t isSensor) {
	if (system == nullptr)
		return;

	JPH::BodyLockWrite lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ToBodyID(bodyID));
	if (lock.Succeeded())
		lock.GetBody().SetIsSensor(isSensor != 0);
}

void JPH_PhysicsSystem_SetBodyMaterialProperties(
	JPH_PhysicsSystemRef system, JPH_BodyID bodyID, float density, float friction, float restitution,
	float frictionWeight, float restitutionWeight) {
	if (system == nullptr)
		return;

	auto *physics = ToPhysicsSystem(system);
	const JPH::BodyID id = ToBodyID(bodyID);
	bool dynamic, wakeContacts;
	JPH::AABox contactBounds;
	{
		JPH::BodyLockWrite lock(physics->GetBodyLockInterface(), id);
		if (!lock.Succeeded() || !lock.GetBody().IsRigidBody())
			return;

		auto &body = lock.GetBody();
		body.SetFriction(friction);
		body.SetRestitution(restitution);
		body.SetUserData(PackMaterialWeights(frictionWeight, restitutionWeight));
		dynamic = body.IsDynamic();
		wakeContacts = body.IsStatic() && body.IsInBroadPhase() && !body.IsSensor();
		if (wakeContacts) {
			contactBounds = body.GetWorldSpaceBounds();
			contactBounds.ExpandBy(JPH::Vec3::sReplicate(physics->GetPhysicsSettings().mSpeculativeContactDistance));
		}
		if (dynamic) {
			const float mass = density * body.GetShape()->GetVolume();
			if (mass > 0.0f && std::isfinite(mass))
				body.GetMotionProperties()->ScaleToMass(mass);
		}
	}
	physics->GetBodyInterface().InvalidateContactCache(id);
	if (dynamic)
		physics->GetBodyInterface().ActivateBody(id);
	if (wakeContacts)
		physics->GetBodyInterface().ActivateBodiesInAABox(contactBounds, JPH::BroadPhaseLayerFilter(), JPH::ObjectLayerFilter());
}

int32_t JPH_PhysicsSystem_IsBodySensor(JPH_PhysicsSystemRef system, JPH_BodyID bodyID) {
	if (system == nullptr)
		return 0;

	JPH::BodyLockRead lock(ToPhysicsSystem(system)->GetBodyLockInterface(), ToBodyID(bodyID));
	return lock.Succeeded() && lock.GetBody().IsSensor() ? 1 : 0;
}

void JPH_MotionProperties_SetLinearDamping(JPH_MotionPropertiesRef motionProperties, float damping) {
	if (motionProperties != nullptr)
		ToMotionProperties(motionProperties)->SetLinearDamping(damping);
}

void JPH_MotionProperties_SetAngularDamping(JPH_MotionPropertiesRef motionProperties, float damping) {
	if (motionProperties != nullptr)
		ToMotionProperties(motionProperties)->SetAngularDamping(damping);
}

void JPH_MotionProperties_SetGravityFactor(JPH_MotionPropertiesRef motionProperties, float factor) {
	if (motionProperties != nullptr)
		ToMotionProperties(motionProperties)->SetGravityFactor(factor);
}

void JPH_MotionProperties_SetMaxLinearVelocity(JPH_MotionPropertiesRef motionProperties, float maxVelocity) {
	if (motionProperties != nullptr)
		ToMotionProperties(motionProperties)->SetMaxLinearVelocity(maxVelocity);
}

void JPH_MotionProperties_SetMaxAngularVelocity(JPH_MotionPropertiesRef motionProperties, float maxVelocity) {
	if (motionProperties != nullptr)
		ToMotionProperties(motionProperties)->SetMaxAngularVelocity(maxVelocity);
}

float JPH_MotionProperties_GetInverseMass(JPH_MotionPropertiesRef motionProperties) {
	return motionProperties != nullptr ? ToMotionProperties(motionProperties)->GetInverseMassUnchecked() : 0.0f;
}

void JPH_PhysicsSystem_GetGravity(JPH_PhysicsSystemRef system, JPH_Vec3 *outGravity) {
	if (system == nullptr || outGravity == nullptr)
		return;

	*outGravity = FromJPH(ToPhysicsSystem(system)->GetGravity());
}

void JPH_PhysicsSystem_GetPhysicsSettings(JPH_PhysicsSystemRef system, JPH_PhysicsSettings *outSettings) {
	if (system == nullptr || outSettings == nullptr)
		return;

	const JPH::PhysicsSettings &current = ToPhysicsSystem(system)->GetPhysicsSettings();
	std::memset(outSettings, 0, sizeof(*outSettings));
	outSettings->numVelocitySteps = current.mNumVelocitySteps;
	outSettings->numPositionSteps = current.mNumPositionSteps;
	outSettings->speculativeContactDistance = current.mSpeculativeContactDistance;
	outSettings->minVelocityForRestitution = current.mMinVelocityForRestitution;
	outSettings->timeBeforeSleep = current.mTimeBeforeSleep;
	outSettings->pointVelocitySleepThreshold = current.mPointVelocitySleepThreshold;
	outSettings->allowSleeping = current.mAllowSleeping ? 1u : 0u;
}

uint32_t JPH_PhysicsSystem_GetMaxBodies(JPH_PhysicsSystemRef system) {
	return system != nullptr ? ToPhysicsSystem(system)->GetMaxBodies() : 0;
}

uint32_t JPH_PhysicsSystem_GetNumBodies(JPH_PhysicsSystemRef system) {
	return system != nullptr ? ToPhysicsSystem(system)->GetNumBodies() : 0;
}

uint32_t JPH_PhysicsSystem_GetNumActiveBodies(JPH_PhysicsSystemRef system) {
	return system != nullptr ? ToPhysicsSystem(system)->GetNumActiveBodies(JPH::EBodyType::RigidBody) : 0;
}

uint32_t JPH_PhysicsSystem_CastRayAll(
	JPH_PhysicsSystemRef system,
	const JPH_RVec3 *origin,
	const JPH_Vec3 *direction,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	JPH_RayCastResult *outResults,
	uint32_t maxResults) {
	if (system == nullptr || origin == nullptr || direction == nullptr || outResults == nullptr || maxResults == 0)
		return 0;

	JPH::PhysicsSystem *physicsSystem = ToPhysicsSystem(system);
	const JPH::RRayCast ray(ToJPH(*origin), ToJPH(*direction));

	const bool filtering = filterMode != 0 && bodyIDs != nullptr;
	const BodyIDFilter bodyFilter(filtering ? bodyIDs : nullptr, filtering ? bodyIDCount : 0, filterMode);

	JPH::RayCastSettings settings;
	JPH::AllHitCollisionCollector<JPH::CastRayCollector> collector;
	physicsSystem->GetNarrowPhaseQuery().CastRay(
		ray,
		settings,
		collector,
		JPH::BroadPhaseLayerFilter(),
		JPH::ObjectLayerFilter(),
		bodyFilter,
		JPH::ShapeFilter());

	collector.Sort();

	uint32_t written = 0;
	for (const JPH::RayCastResult &hit : collector.mHits) {
		if (written >= maxResults)
			break;
		if (FillRayResult(physicsSystem, ray, hit, outResults[written]))
			++written;
	}
	return written;
}

uint32_t JPH_PhysicsSystem_OverlapShape(
	JPH_PhysicsSystemRef system,
	JPH_ShapeRef shape,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	JPH_BodyID *outBodyIDs,
	uint32_t maxResults) {
	return JPH_PhysicsSystem_OverlapShapeEx(
		system, shape, position, rotation, 0.0f, 0, bodyIDs, bodyIDCount, filterMode, outBodyIDs, maxResults);
}

static bool IsPlanarContactFace(const JPH::CollideShapeResult::Face &face, JPH::Vec3Arg axis) {
	if (face.size() < 3)
		return false;
	const JPH::Vec3 normal = (face[1] - face[0]).Cross(face[2] - face[0]);
	const float alignment = normal.Dot(axis);
	return alignment * alignment > 0.999f * normal.LengthSq() * axis.LengthSq();
}

uint32_t JPH_PhysicsSystem_OverlapShapeEx(
	JPH_PhysicsSystemRef system,
	JPH_ShapeRef shape,
	const JPH_RVec3 *position,
	const JPH_Quat *rotation,
	float maxSeparationDistance,
	int32_t planarOnly,
	const JPH_BodyID *bodyIDs,
	uint32_t bodyIDCount,
	int32_t filterMode,
	JPH_BodyID *outBodyIDs,
	uint32_t maxResults) {
	if (system == nullptr || shape == nullptr || position == nullptr || rotation == nullptr || outBodyIDs == nullptr || maxResults == 0)
		return 0;

	JPH::PhysicsSystem *physicsSystem = ToPhysicsSystem(system);
	JPH::Shape *jphShape = ToShape(shape);

	const JPH::RVec3 basePosition = ToJPH(*position);
	const JPH::Quat jphRotation = ToJPH(*rotation);

	const JPH::RMat44 comTransform = JPH::RMat44::sRotationTranslation(
		jphRotation, basePosition + jphRotation * jphShape->GetCenterOfMass());

	const bool filtering = filterMode != 0 && bodyIDs != nullptr;
	const BodyIDFilter bodyFilter(filtering ? bodyIDs : nullptr, filtering ? bodyIDCount : 0, filterMode);

	JPH::CollideShapeSettings settings;
	settings.mMaxSeparationDistance = maxSeparationDistance;
	if (planarOnly)
		settings.mCollectFacesMode = JPH::ECollectFacesMode::CollectFaces;
	JPH::AllHitCollisionCollector<JPH::CollideShapeCollector> collector;
	physicsSystem->GetNarrowPhaseQuery().CollideShape(
		jphShape,
		JPH::Vec3::sReplicate(1.0f),
		comTransform,
		settings,
		basePosition,
		collector,
		JPH::BroadPhaseLayerFilter(),
		JPH::ObjectLayerFilter(),
		bodyFilter,
		JPH::ShapeFilter());

	std::vector<JPH_BodyID> ids;
	ids.reserve(collector.mHits.size());
	for (const JPH::CollideShapeResult &hit : collector.mHits) {
		if (planarOnly && (hit.mPenetrationDepth > maxSeparationDistance ||
						  !IsPlanarContactFace(hit.mShape1Face, hit.mPenetrationAxis) ||
						  !IsPlanarContactFace(hit.mShape2Face, hit.mPenetrationAxis)))
			continue;
		ids.push_back(hit.mBodyID2.GetIndexAndSequenceNumber());
	}

	std::sort(ids.begin(), ids.end());
	ids.erase(std::unique(ids.begin(), ids.end()), ids.end());

	const uint32_t count = static_cast<uint32_t>(std::min<size_t>(ids.size(), maxResults));
	for (uint32_t i = 0; i < count; ++i)
		outBodyIDs[i] = ids[i];
	return count;
}

#include "assembly.inc"
