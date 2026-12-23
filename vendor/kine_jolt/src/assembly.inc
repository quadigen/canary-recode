namespace {

struct AssemblyBody {
	JPH::Body *body = nullptr;
	JPH::Vec3 localCenter;
	JPH::Quat localRotation;
	JPH::Vec3 offset;
	JPH::Mat44 inertia;
	float mass = 0.0f;
};

struct AssemblyMotion {
	JPH::RVec3 center = JPH::RVec3::sZero();
	JPH::Vec3 localCenter = JPH::Vec3::sZero();
	JPH::Vec3 linear = JPH::Vec3::sZero();
	JPH::Vec3 angular = JPH::Vec3::sZero();
	JPH::Mat44 inverseInertia = JPH::Mat44::sIdentity();
	size_t heaviest = 0;
	bool active = false;
};

constexpr float kAssemblyPositionTolerance = 1.0e-4f;
constexpr float kAssemblyRotationTolerance = 1.0e-5f;

JPH::Mat44 PointInertia(float mass, JPH::Vec3Arg offset) {
	const JPH::Mat44 outer = JPH::Mat44::sOuterProduct(offset, offset);
	JPH::Mat44 result = JPH::Mat44::sScale(offset.LengthSq()) - outer;
	for (int column = 0; column < 3; ++column)
		result.SetColumn3(column, result.GetColumn3(column) * mass);
	return result;
}

void AddInertia(JPH::Mat44 &total, JPH::Mat44Arg part) {
	for (int column = 0; column < 3; ++column)
		total.SetColumn3(column, total.GetColumn3(column) + part.GetColumn3(column));
}

bool GatherAssembly(
	JPH::PhysicsSystem *system,
	const JPH_AssemblyMember *members,
	uint32_t count,
	std::vector<AssemblyBody> &bodies,
	AssemblyMotion &motion) {
	bodies.clear();
	const JPH::BodyLockInterface &locks = system->GetBodyLockInterfaceNoLock();
	double totalMass = 0.0;
	for (uint32_t i = 0; i < count; ++i) {
		JPH::Body *body = locks.TryGetBody(ToBodyID(members[i].body));
		if (body == nullptr || !body->IsDynamic() || !body->IsInBroadPhase())
			return false;
		const JPH::MotionProperties *properties = body->GetMotionProperties();
		const JPH::Vec3 inverse = properties->GetInverseInertiaDiagonal();
		if (properties->GetInverseMass() <= 0.0f || inverse.ReduceMin() <= 0.0f)
			return false;
		AssemblyBody entry;
		entry.body = body;
		entry.mass = 1.0f / properties->GetInverseMass();
		entry.localRotation = ToJPH(members[i].rotation);
		entry.localCenter = ToJPH(members[i].position) + entry.localRotation * body->GetShape()->GetCenterOfMass();
		const JPH::Mat44 axes = JPH::Mat44::sRotation(body->GetRotation() * properties->GetInertiaRotation());
		entry.inertia = axes.Multiply3x3(JPH::Mat44::sScale(inverse.Reciprocal())).Multiply3x3RightTransposed(axes);
		motion.center += JPH::RVec3(body->GetCenterOfMassPosition() - JPH::RVec3::sZero()) * entry.mass;
		motion.localCenter += entry.localCenter * entry.mass;
		motion.linear += body->GetLinearVelocity() * entry.mass;
		motion.active = motion.active || body->IsActive();
		totalMass += entry.mass;
		if (bodies.empty() || entry.mass > bodies[motion.heaviest].mass)
			motion.heaviest = bodies.size();
		bodies.push_back(entry);
	}
	if (bodies.empty())
		return false;
	motion.center /= totalMass;
	motion.localCenter /= float(totalMass);
	motion.linear /= float(totalMass);
	JPH::Mat44 inertia = JPH::Mat44::sZero();
	JPH::Vec3 momentum = JPH::Vec3::sZero();
	for (AssemblyBody &entry : bodies) {
		entry.offset = JPH::Vec3(entry.body->GetCenterOfMassPosition() - motion.center);
		AddInertia(inertia, entry.inertia);
		AddInertia(inertia, PointInertia(entry.mass, entry.offset));
		momentum += entry.inertia.Multiply3x3(entry.body->GetAngularVelocity()) +
			entry.offset.Cross(entry.body->GetLinearVelocity() - motion.linear) * entry.mass;
	}
	inertia.SetTranslation(JPH::Vec3::sZero());
	inertia(3, 3) = 1.0f;
	motion.inverseInertia = inertia.Inversed3x3();
	motion.angular = motion.inverseInertia.Multiply3x3(momentum);
	return !motion.center.IsNaN() && !motion.linear.IsNaN() && !motion.angular.IsNaN();
}

void ApplyAssemblyVelocity(const std::vector<AssemblyBody> &bodies, JPH::Vec3Arg linear, JPH::Vec3Arg angular) {
	for (const AssemblyBody &entry : bodies) {
		entry.body->SetLinearVelocityClamped(linear + angular.Cross(entry.offset));
		entry.body->SetAngularVelocityClamped(angular);
	}
}

void MoveAssemblyBody(JPH::BodyInterface &interface, JPH::Body &body, JPH::RVec3Arg position, JPH::QuatArg rotation) {
	const float turned = 1.0f - std::abs(body.GetRotation().Dot(rotation));
	if (JPH::Vec3(position - body.GetPosition()).LengthSq() <= JPH::Square(kAssemblyPositionTolerance) &&
		turned <= kAssemblyRotationTolerance * kAssemblyRotationTolerance)
		return;
	interface.SetPositionAndRotation(body.GetID(), position, rotation, JPH::EActivation::DontActivate);
}

thread_local std::vector<AssemblyBody> sAssemblyBodies;

void SettleAssembly(JPH::PhysicsSystem *physics, const JPH_AssemblyMember *members, uint32_t count) {
	AssemblyMotion motion;
	std::vector<AssemblyBody> &bodies = sAssemblyBodies;
	if (!GatherAssembly(physics, members, count, bodies, motion) || !motion.active)
		return;
	const AssemblyBody &heaviest = bodies[motion.heaviest];
	JPH::Quat rotation = heaviest.body->GetRotation() * heaviest.localRotation.Conjugated();
	for (int iteration = 0; iteration < 2; ++iteration) {
		JPH::Vec3 turn = JPH::Vec3::sZero();
		for (const AssemblyBody &entry : bodies) {
			const JPH::Vec3 expected = rotation * (entry.localCenter - motion.localCenter);
			const JPH::Quat error =
				(entry.body->GetRotation() * (rotation * entry.localRotation).Conjugated()).EnsureWPositive();
			turn += expected.Cross(entry.offset - expected) * entry.mass +
				entry.inertia.Multiply3x3(error.GetXYZ() * 2.0f);
		}
		turn = motion.inverseInertia.Multiply3x3(turn);
		const float angle = turn.Length();
		if (angle > 1.0e-9f)
			rotation = (JPH::Quat::sRotation(turn / angle, angle) * rotation).Normalized();
	}
	if (rotation.IsNaN())
		return;
	JPH::BodyInterface &interface = physics->GetBodyInterfaceNoLock();
	for (AssemblyBody &entry : bodies) {
		const JPH::Quat turned = (rotation * entry.localRotation).Normalized();
		entry.offset = rotation * (entry.localCenter - motion.localCenter);
		MoveAssemblyBody(interface, *entry.body,
			motion.center + entry.offset - turned * entry.body->GetShape()->GetCenterOfMass(), turned);
	}
	ApplyAssemblyVelocity(bodies, motion.linear, motion.angular);
}

constexpr float kAssemblySleepSafeShift = 1.0e-3f;

struct AssemblyPart {
	JPH::BodyID id;
	JPH::Quat rotation;
	JPH::Body *body = nullptr;
	JPH::Vec3 localOffset = JPH::Vec3::sZero();
	JPH::Vec3 offset = JPH::Vec3::sZero();
	JPH::Vec3 proxyInertia = JPH::Vec3::sZero();
	float proxyMass = 0.0f;
	float inverseMass = 0.0f;
	JPH::Vec3 inverseInertia = JPH::Vec3::sZero();
	float linearDamping = 0.0f;
	float angularDamping = 0.0f;
	float gravityFactor = 0.0f;
	bool pushed = false;
};

class AssemblyConstraintSettings final : public JPH::ConstraintSettings {
public:
	AssemblyConstraintSettings() {
		mConstraintPriority = 1;
		mNumVelocityStepsOverride = 16;
		mNumPositionStepsOverride = 4;
	}
};

class AssemblyConstraint final : public JPH::Constraint {
public:
	AssemblyConstraint(JPH::PhysicsSystem *system, const JPH_AssemblyMember *members, uint32_t count)
		: JPH::Constraint(AssemblyConstraintSettings()), mSystem(system) {
		SetMembers(members, count);
	}

	void SetMembers(const JPH_AssemblyMember *members, uint32_t count) {
		mMembers.assign(members, members + count);
		mParts.resize(count);
		for (uint32_t i = 0; i < count; ++i) {
			mParts[i].id = ToBodyID(members[i].body);
			mParts[i].rotation = ToJPH(members[i].rotation);
		}
	}

	void Begin(const std::unordered_set<uint32_t> &constrained, float deltaTime) {
		mRunning = false;
		AssemblyMotion motion;
		std::vector<AssemblyBody> &bodies = sAssemblyBodies;
		if (!GatherAssembly(mSystem, mMembers.data(), uint32_t(mMembers.size()), bodies, motion) || !motion.active)
			return;
		JPH::BodyInterface &interface = mSystem->GetBodyInterfaceNoLock();
		const AssemblyBody &heaviest = bodies[motion.heaviest];
		mCenter = motion.center;
		mRotation = (heaviest.body->GetRotation() * heaviest.localRotation.Conjugated()).Normalized();
		mLinear = motion.linear;
		if (!mTumbling || !motion.angular.IsClose(mAngular, 1.0e-6f))
			mTurned = mRotation;
		mTumbling = false;
		mAngular = motion.angular;
		mWorldInverse = motion.inverseInertia;
		mMass = 0.0f;
		JPH::Mat44 inertia = JPH::Mat44::sZero();
		JPH::Vec3 force = JPH::Vec3::sZero(), torque = JPH::Vec3::sZero();
		float linearDamping = 0.0f, angularDamping = 0.0f;
		for (size_t i = 0; i < mParts.size(); ++i) {
			AssemblyPart &part = mParts[i];
			const AssemblyBody &source = bodies[i];
			part.body = source.body;
			if (!part.body->IsActive())
				interface.ActivateBody(part.id);
			JPH::MotionProperties *properties = part.body->GetMotionProperties();
			part.inverseMass = properties->GetInverseMass();
			part.inverseInertia = properties->GetInverseInertiaDiagonal();
			part.linearDamping = properties->GetLinearDamping();
			part.angularDamping = properties->GetAngularDamping();
			part.gravityFactor = properties->GetGravityFactor();
			part.localOffset = source.localCenter - motion.localCenter;
			part.offset = source.offset;
			mMass += source.mass;
			const JPH::Mat44 axes = JPH::Mat44::sRotation(source.localRotation * properties->GetInertiaRotation());
			AddInertia(inertia, axes.Multiply3x3(JPH::Mat44::sScale(part.inverseInertia.Reciprocal())).Multiply3x3RightTransposed(axes));
			AddInertia(inertia, PointInertia(source.mass, part.localOffset));
			const JPH::Vec3 pull = part.body->GetAccumulatedForce() +
				mSystem->GetGravity() * (part.gravityFactor * source.mass);
			force += pull;
			torque += part.body->GetAccumulatedTorque() + part.offset.Cross(pull);
			linearDamping += part.linearDamping * source.mass;
			angularDamping += part.angularDamping * source.mass;
		}
		inertia(3, 3) = 1.0f;
		mInertia = inertia;
		mInverseInertia = inertia.Inversed3x3();
		mAcceleration = force / mMass;
		mTorque = torque;
		mLinearDamping = linearDamping / mMass;
		mAngularDamping = angularDamping / mMass;
		ShareMass(constrained, deltaTime);
		for (AssemblyPart &part : mParts) {
			JPH::MotionProperties *properties = part.body->GetMotionProperties();
			properties->SetInverseMass(1.0f / part.proxyMass);
			properties->SetInverseInertia(part.proxyInertia.Reciprocal(), properties->GetInertiaRotation());
			properties->SetLinearDamping(0.0f);
			properties->SetAngularDamping(0.0f);
			properties->SetGravityFactor(0.0f);
			part.body->ResetForce();
			part.body->ResetTorque();
		}
		WriteVelocities();
		mRunning = true;
	}

	void End() {
		if (!mRunning) {
			SettleAssembly(mSystem, mMembers.data(), uint32_t(mMembers.size()));
			return;
		}
		mRunning = false;
		bool active = false;
		for (const AssemblyPart &part : mParts)
			active = active || part.body->IsActive();
		if (active) {
			SyncVelocities();
			SyncPositions();
			for (AssemblyPart &part : mParts)
				part.offset = mRotation * part.localOffset;
			WriteVelocities();
			mTumbling = true;
		}
		for (AssemblyPart &part : mParts) {
			JPH::MotionProperties *properties = part.body->GetMotionProperties();
			properties->SetInverseMass(part.inverseMass);
			properties->SetInverseInertia(part.inverseInertia, properties->GetInertiaRotation());
			properties->SetLinearDamping(part.linearDamping);
			properties->SetAngularDamping(part.angularDamping);
			properties->SetGravityFactor(part.gravityFactor);
		}
		if (!active)
			return;
		JPH::BodyInterface &interface = mSystem->GetBodyInterfaceNoLock();
		for (const AssemblyPart &part : mParts) {
			if (part.body->IsActive()) {
				part.body->SetLinearVelocityClamped(part.body->GetLinearVelocity());
				part.body->SetAngularVelocityClamped(part.body->GetAngularVelocity());
			}
			if (mShift > kAssemblySleepSafeShift)
				interface.SetPositionAndRotation(part.id, part.body->GetPosition(), part.body->GetRotation(),
					JPH::EActivation::DontActivate);
		}
	}

	JPH::EConstraintSubType GetSubType() const override { return JPH::EConstraintSubType::User1; }
	void NotifyShapeChanged(const JPH::BodyID &, JPH::Vec3Arg) override { }
	void ResetWarmStart() override { }
	bool IsActive() const override { return JPH::Constraint::IsActive() && mRunning; }

	void SetupVelocityConstraint(float deltaTime) override {
		mDeltaTime = deltaTime;
		mPredict = true;
	}

	void WarmStartVelocityConstraint(float) override {
		SyncVelocities();
		const JPH::Vec3 momentum = WorldInertia(mInertia, mTurned).Multiply3x3(mAngular);
		const float energy = mAngular.Dot(momentum);
		mTurned = mRotation;
		mWorldInverse = WorldInertia(mInverseInertia, mRotation);
		mAngular = mWorldInverse.Multiply3x3(momentum);
		const float gained = mAngular.Dot(momentum);
		if (gained > energy && gained > 0.0f)
			mAngular *= std::sqrt(std::max(energy, 0.0f) / gained);
		mLinear = (mLinear + mAcceleration * mDeltaTime) * std::max(0.0f, 1.0f - mLinearDamping * mDeltaTime);
		mAngular = (mAngular + mWorldInverse.Multiply3x3(mTorque) * mDeltaTime) *
			std::max(0.0f, 1.0f - mAngularDamping * mDeltaTime);
		for (AssemblyPart &part : mParts)
			part.offset = mRotation * part.localOffset;
		WriteVelocities();
	}

	bool SolveVelocityConstraint(float) override { return SyncVelocities(); }

	bool SolvePositionConstraint(float deltaTime, float) override {
		if (mPredict) {
			mPredict = false;
			mCenter += mLinear * deltaTime;
			mRotation = Turned(mRotation, mAngular * deltaTime);
		}
		return SyncPositions();
	}

	void BuildIslands(JPH::uint32 index, JPH::IslandBuilder &builder, JPH::BodyManager &) override {
		JPH::uint32 lowest = mParts.front().body->GetIndexInActiveBodiesInternal();
		for (const AssemblyPart &part : mParts)
			lowest = std::min(lowest, part.body->GetIndexInActiveBodiesInternal());
		for (const AssemblyPart &part : mParts)
			builder.LinkBodies(lowest, part.body->GetIndexInActiveBodiesInternal());
		builder.LinkConstraint(index, lowest);
	}

	JPH::uint BuildIslandSplits(JPH::LargeIslandSplitter &splitter) const override {
		JPH::uint split = 0;
		for (const AssemblyPart &part : mParts)
			split = splitter.AssignToNonParallelSplit(part.body);
		return split;
	}

	JPH::Ref<JPH::ConstraintSettings> GetConstraintSettings() const override { return new AssemblyConstraintSettings(); }
#ifdef JPH_DEBUG_RENDERER
	void DrawConstraint(JPH::DebugRenderer *) const override { }
#endif

	JPH::PhysicsSystem *System() const { return mSystem; }

private:
	static JPH::Mat44 WorldInertia(JPH::Mat44Arg inertia, JPH::QuatArg rotation) {
		const JPH::Mat44 axes = JPH::Mat44::sRotation(rotation);
		return axes.Multiply3x3(inertia).Multiply3x3RightTransposed(axes);
	}

	static JPH::Quat Turned(JPH::QuatArg rotation, JPH::Vec3Arg turn) {
		const float angle = turn.Length();
		return angle > 1.0e-9f ? (JPH::Quat::sRotation(turn / angle, angle) * rotation).Normalized() : rotation;
	}

	static bool Touches(const JPH::Body &obstacle, const JPH::AABox &bounds) {
		if (!obstacle.GetWorldSpaceBounds().Overlaps(bounds))
			return false;
		if (!obstacle.IsRigidBody() || obstacle.GetShape()->GetType() != JPH::EShapeType::Mesh)
			return true;
		const JPH::TransformedShape shape = obstacle.GetTransformedShape();
		JPH::Shape::GetTrianglesContext context;
		JPH::Float3 vertices[3 * JPH::Shape::cGetTrianglesMinTrianglesRequested];
		shape.GetTrianglesStart(context, bounds, JPH::RVec3::sZero());
		int found;
		while ((found = shape.GetTrianglesNext(context, JPH::Shape::cGetTrianglesMinTrianglesRequested, vertices)) > 0) {
			for (int triangle = 0; triangle < found; ++triangle) {
				JPH::AABox extent;
				for (int corner = 0; corner < 3; ++corner)
					extent.Encapsulate(JPH::Vec3(vertices[triangle * 3 + corner]));
				if (extent.Overlaps(bounds))
					return true;
			}
		}
		return false;
	}

	void ShareMass(const std::unordered_set<uint32_t> &constrained, float deltaTime) {
		const float reach = mSystem->GetPhysicsSettings().mSpeculativeContactDistance + 0.05f;
		const auto swept = [&](const AssemblyPart &part) {
			JPH::AABox bounds = part.body->GetWorldSpaceBounds();
			const JPH::Vec3 travel = (part.body->GetLinearVelocity() + mAcceleration * deltaTime) * deltaTime;
			JPH::AABox moved = bounds;
			moved.Translate(travel);
			bounds.Encapsulate(moved);
			bounds.ExpandBy(JPH::Vec3::sReplicate(reach));
			return bounds;
		};
		JPH::AABox whole;
		for (const AssemblyPart &part : mParts)
			whole.Encapsulate(swept(part));
		JPH::AllHitCollisionCollector<JPH::CollideShapeBodyCollector> nearby;
		mSystem->GetBroadPhaseQuery().CollideAABox(whole, nearby);
		const JPH::BodyLockInterface &locks = mSystem->GetBodyLockInterfaceNoLock();
		const JPH::CollisionGroup::GroupID group = mParts.front().body->GetCollisionGroup().GetGroupID();
		std::vector<const JPH::Body *> obstacles;
		for (const JPH::BodyID &id : nearby.mHits) {
			const JPH::Body *body = locks.TryGetBody(id);
			if (body != nullptr && !body->IsSensor() &&
				(group == JPH::CollisionGroup::cInvalidGroup || body->GetCollisionGroup().GetGroupID() != group))
				obstacles.push_back(body);
		}
		uint32_t shares = 0;
		for (AssemblyPart &part : mParts) {
			part.pushed = constrained.count(part.id.GetIndexAndSequenceNumber()) != 0;
			if (!part.pushed && !part.body->IsSensor()) {
				const JPH::AABox bounds = swept(part);
				part.pushed = std::any_of(obstacles.begin(), obstacles.end(),
					[&](const JPH::Body *obstacle) { return Touches(*obstacle, bounds); });
			}
			shares += part.pushed;
		}
		const JPH::Vec3 rows(mInverseInertia.GetColumn3(0).Abs().Dot(JPH::Vec3::sOne()),
			mInverseInertia.GetColumn3(1).Abs().Dot(JPH::Vec3::sOne()),
			mInverseInertia.GetColumn3(2).Abs().Dot(JPH::Vec3::sOne()));
		const float softest = rows.ReduceMax();
		for (AssemblyPart &part : mParts) {
			const float mass = 1.0f / part.inverseMass;
			const JPH::Vec3 inertia = part.inverseInertia.Reciprocal();
			float share = 1.0f;
			if (part.pushed) {
				const float arm = part.offset.Length() + part.body->GetShape()->GetLocalBounds().GetExtent().Length();
				const float response = float(shares) * (1.0f / mMass + arm * arm * softest);
				share = std::max(0.5f, std::min(1.0f / (response * mass),
					1.0f / (float(shares) * softest * inertia.ReduceMax())));
			}
			part.proxyMass = mass * share;
			part.proxyInertia = inertia * share;
		}
	}

	void WriteVelocities() {
		for (AssemblyPart &part : mParts) {
			part.body->GetMotionProperties()->SetLinearVelocity(mLinear + mAngular.Cross(part.offset));
			part.body->GetMotionProperties()->SetAngularVelocity(mAngular);
		}
	}

	JPH::Vec3 ProxyMomentum(const AssemblyPart &part, JPH::Vec3Arg turn) const {
		const JPH::Quat axes = part.body->GetRotation() * part.body->GetMotionProperties()->GetInertiaRotation();
		return axes * (part.proxyInertia * axes.InverseRotate(turn));
	}

	bool SyncVelocities() {
		JPH::Vec3 push = JPH::Vec3::sZero(), twist = JPH::Vec3::sZero();
		bool changed = false;
		for (const AssemblyPart &part : mParts) {
			const JPH::Vec3 slip = part.body->GetLinearVelocity() - mLinear - mAngular.Cross(part.offset);
			const JPH::Vec3 spin = part.body->GetAngularVelocity() - mAngular;
			if (slip.LengthSq() < 1.0e-12f && spin.LengthSq() < 1.0e-12f)
				continue;
			changed = true;
			const JPH::Vec3 impulse = slip * part.proxyMass;
			push += impulse;
			twist += part.offset.Cross(impulse) + ProxyMomentum(part, spin);
		}
		if (!changed)
			return false;
		mLinear += push / mMass;
		mAngular += mWorldInverse.Multiply3x3(twist);
		WriteVelocities();
		return true;
	}

	bool SyncPositions() {
		const JPH::Mat44 inverse = WorldInertia(mInverseInertia, mRotation);
		JPH::Vec3 push = JPH::Vec3::sZero(), twist = JPH::Vec3::sZero();
		mShift = 0.0f;
		for (AssemblyPart &part : mParts) {
			const JPH::Vec3 offset = mRotation * part.localOffset;
			const JPH::Vec3 slip = JPH::Vec3(part.body->GetCenterOfMassPosition() - mCenter) - offset;
			const JPH::Vec3 turn = (part.body->GetRotation() * (mRotation * part.rotation).Conjugated())
				.EnsureWPositive().GetXYZ() * 2.0f;
			mShift = std::max({mShift, slip.Length(), turn.Length()});
			const JPH::Vec3 impulse = slip * part.proxyMass;
			push += impulse;
			twist += offset.Cross(impulse) + ProxyMomentum(part, turn);
		}
		if (mShift < 1.0e-6f)
			return false;
		mCenter += push / mMass;
		mRotation = Turned(mRotation, inverse.Multiply3x3(twist));
		for (AssemblyPart &part : mParts) {
			const JPH::Quat rotation = (mRotation * part.rotation).Normalized();
			part.body->SetPositionAndRotationInternal(
				mCenter + mRotation * part.localOffset - rotation * part.body->GetShape()->GetCenterOfMass(), rotation, false);
		}
		return true;
	}

	JPH::PhysicsSystem *mSystem;
	std::vector<JPH_AssemblyMember> mMembers;
	std::vector<AssemblyPart> mParts;
	JPH::RVec3 mCenter = JPH::RVec3::sZero();
	JPH::Quat mRotation = JPH::Quat::sIdentity();
	JPH::Quat mTurned = JPH::Quat::sIdentity();
	JPH::Vec3 mLinear = JPH::Vec3::sZero();
	JPH::Vec3 mAngular = JPH::Vec3::sZero();
	JPH::Vec3 mAcceleration = JPH::Vec3::sZero();
	JPH::Vec3 mTorque = JPH::Vec3::sZero();
	JPH::Mat44 mInertia = JPH::Mat44::sIdentity();
	JPH::Mat44 mInverseInertia = JPH::Mat44::sIdentity();
	JPH::Mat44 mWorldInverse = JPH::Mat44::sIdentity();
	float mMass = 0.0f;
	float mLinearDamping = 0.0f;
	float mAngularDamping = 0.0f;
	float mDeltaTime = 0.0f;
	float mShift = 0.0f;
	bool mPredict = false;
	bool mRunning = false;
	bool mTumbling = false;
};

}

JPH_AssemblyRef JPH_Assembly_Create(JPH_PhysicsSystemRef system, const JPH_AssemblyMember *members, uint32_t count) {
	if (system == nullptr || members == nullptr || count < 2)
		return nullptr;
	auto *assembly = new AssemblyConstraint(ToPhysicsSystem(system), members, count);
	assembly->AddRef();
	ToPhysicsSystem(system)->AddConstraint(assembly);
	return reinterpret_cast<JPH_AssemblyRef>(assembly);
}

void JPH_Assembly_SetMembers(JPH_AssemblyRef assembly, const JPH_AssemblyMember *members, uint32_t count) {
	if (assembly == nullptr || members == nullptr || count < 2)
		return;
	reinterpret_cast<AssemblyConstraint *>(assembly)->SetMembers(members, count);
}

void JPH_Assembly_Destroy(JPH_AssemblyRef assembly) {
	if (assembly == nullptr)
		return;
	auto *constraint = reinterpret_cast<AssemblyConstraint *>(assembly);
	constraint->System()->RemoveConstraint(constraint);
	constraint->Release();
}

void JPH_Assemblies_Begin(
	JPH_PhysicsSystemRef system, const JPH_AssemblyRef *assemblies, uint32_t count, float deltaTime) {
	if (system == nullptr || assemblies == nullptr || count == 0)
		return;
	std::unordered_set<uint32_t> constrained;
	for (const JPH::Ref<JPH::Constraint> &constraint : ToPhysicsSystem(system)->GetConstraints()) {
		if (!constraint->GetEnabled() || constraint->GetType() != JPH::EConstraintType::TwoBodyConstraint)
			continue;
		const auto *joint = static_cast<const JPH::TwoBodyConstraint *>(constraint.GetPtr());
		constrained.insert(joint->GetBody1()->GetID().GetIndexAndSequenceNumber());
		constrained.insert(joint->GetBody2()->GetID().GetIndexAndSequenceNumber());
	}
	for (uint32_t i = 0; i < count; ++i)
		if (assemblies[i] != nullptr)
			reinterpret_cast<AssemblyConstraint *>(assemblies[i])->Begin(constrained, deltaTime);
}

void JPH_Assemblies_End(const JPH_AssemblyRef *assemblies, uint32_t count) {
	for (uint32_t i = 0; assemblies != nullptr && i < count; ++i)
		if (assemblies[i] != nullptr)
			reinterpret_cast<AssemblyConstraint *>(assemblies[i])->End();
}

void JPH_PhysicsSystem_PlaceAssembly(
	JPH_PhysicsSystemRef system, const JPH_AssemblyMember *members, uint32_t count, uint32_t lead) {
	if (system == nullptr || members == nullptr || lead >= count)
		return;
	JPH::PhysicsSystem *physics = ToPhysicsSystem(system);
	const JPH::BodyLockInterface &locks = physics->GetBodyLockInterfaceNoLock();
	const JPH::Body *leader = locks.TryGetBody(ToBodyID(members[lead].body));
	if (leader == nullptr)
		return;
	const JPH::Quat rotation = (leader->GetRotation() * ToJPH(members[lead].rotation).Conjugated()).Normalized();
	const JPH::RVec3 origin = leader->GetPosition() - rotation * ToJPH(members[lead].position);
	JPH::BodyInterface &interface = physics->GetBodyInterfaceNoLock();
	for (uint32_t i = 0; i < count; ++i) {
		JPH::Body *body = i == lead ? nullptr : locks.TryGetBody(ToBodyID(members[i].body));
		if (body != nullptr)
			MoveAssemblyBody(interface, *body, origin + rotation * ToJPH(members[i].position),
				(rotation * ToJPH(members[i].rotation)).Normalized());
	}
}

int32_t JPH_PhysicsSystem_GetAssemblyVelocity(
	JPH_PhysicsSystemRef system,
	const JPH_AssemblyMember *members,
	uint32_t count,
	JPH_Vec3 *linear,
	JPH_Vec3 *angular) {
	if (system == nullptr || members == nullptr || linear == nullptr || angular == nullptr)
		return 0;
	AssemblyMotion motion;
	if (!GatherAssembly(ToPhysicsSystem(system), members, count, sAssemblyBodies, motion))
		return 0;
	*linear = FromJPH(motion.linear);
	*angular = FromJPH(motion.angular);
	return 1;
}

int32_t JPH_PhysicsSystem_SetAssemblyVelocity(
	JPH_PhysicsSystemRef system,
	const JPH_AssemblyMember *members,
	uint32_t count,
	JPH_BodyID reference,
	const JPH_Vec3 *linear,
	const JPH_Vec3 *angular) {
	if (system == nullptr || members == nullptr)
		return 0;
	AssemblyMotion motion;
	std::vector<AssemblyBody> &bodies = sAssemblyBodies;
	JPH::PhysicsSystem *physics = ToPhysicsSystem(system);
	if (!GatherAssembly(physics, members, count, bodies, motion))
		return 0;
	const JPH::Vec3 spin = angular != nullptr ? ToJPH(*angular) : motion.angular;
	JPH::Vec3 velocity = linear != nullptr ? ToJPH(*linear) : motion.linear;
	if (linear != nullptr)
		for (const AssemblyBody &entry : bodies)
			if (entry.body->GetID() == ToBodyID(reference))
				velocity -= spin.Cross(entry.offset);
	ApplyAssemblyVelocity(bodies, velocity, spin);
	JPH::BodyInterface &interface = physics->GetBodyInterfaceNoLock();
	for (const AssemblyBody &entry : bodies)
		interface.ActivateBody(entry.body->GetID());
	return 1;
}
