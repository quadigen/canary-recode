struct KineLodRange {
    uint32_t offset = 0, count = 0;
};

struct KineLodLevel {
    KineLodRange whole;
    std::vector<KineLodRange> primitives;
    float error = 0.0f;
};

struct KineLodResult {
    std::vector<uint32_t> indices;
    std::vector<KineLodLevel> levels;
};

struct KineLodJob {
    std::vector<math::float3> positions;
    std::vector<math::float3> normals;
    std::vector<uint32_t> indices;
    std::vector<KineLodRange> ranges;
    KineLodResult result;
    std::atomic<bool> done{false};
    std::atomic<bool> cancelled{false};
};

struct KineMeshLods {
    std::shared_ptr<KineLodJob> job;
    IndexBuffer *ib = nullptr;
    std::vector<KineLodLevel> levels;
    bool requested = false;
};

static constexpr uint32_t KINE_LOD_MIN_TRIANGLES = 512;
static constexpr uint32_t KINE_LOD_MAX_TRIANGLES = 2000000;

struct KineQuadric {
    double a00 = 0, a01 = 0, a02 = 0, a11 = 0, a12 = 0, a22 = 0;
    double b0 = 0, b1 = 0, b2 = 0, c = 0, weight = 0;

    void addPlane(const math::double3 &n, double d, double w) {
        a00 += w * n.x * n.x; a01 += w * n.x * n.y; a02 += w * n.x * n.z;
        a11 += w * n.y * n.y; a12 += w * n.y * n.z; a22 += w * n.z * n.z;
        b0 += w * n.x * d; b1 += w * n.y * d; b2 += w * n.z * d;
        c += w * d * d;
        weight += w;
    }
    void add(const KineQuadric &o) {
        a00 += o.a00; a01 += o.a01; a02 += o.a02; a11 += o.a11; a12 += o.a12; a22 += o.a22;
        b0 += o.b0; b1 += o.b1; b2 += o.b2; c += o.c; weight += o.weight;
    }
    double error(const math::float3 &point) const {
        const math::double3 p(point);
        const double e = a00 * p.x * p.x + 2 * a01 * p.x * p.y + 2 * a02 * p.x * p.z + a11 * p.y * p.y +
                2 * a12 * p.y * p.z + a22 * p.z * p.z + 2 * (b0 * p.x + b1 * p.y + b2 * p.z) + c;
        return weight > 0 ? std::max(e, 0.0) / weight : 0.0;
    }
};

class KineSimplifier {
public:
    explicit KineSimplifier(KineLodJob &job) : mJob(job) {}

    void run() {
        const size_t triangleCount = mJob.indices.size() / 3;
        weld();
        mTriangles.resize(triangleCount);
        mPrimitive.assign(triangleCount, 0);
        for (size_t r = 0; r < mJob.ranges.size(); ++r)
            for (size_t t = mJob.ranges[r].offset / 3; t < (mJob.ranges[r].offset + mJob.ranges[r].count) / 3; ++t)
                mPrimitive[t] = uint32_t(r);
        mFaces.resize(mPointCount);
        mQuadrics.resize(mPointCount);
        mVersions.assign(mPointCount, 0);
        mAlive.assign(triangleCount, 1);
        size_t alive = 0;
        for (size_t t = 0; t < triangleCount; ++t) {
            for (int c = 0; c < 3; ++c) mTriangles[t][c] = mJob.indices[t * 3 + c];
            const uint32_t a = point(t, 0), b = point(t, 1), c = point(t, 2);
            if (a == b || b == c || a == c) {
                mAlive[t] = 0;
                continue;
            }
            ++alive;
            const math::double3 pa(mPoints[a]), pb(mPoints[b]), pc(mPoints[c]);
            const math::double3 n = cross(pb - pa, pc - pa);
            const double area = length(n);
            for (uint32_t p : {a, b, c}) {
                mFaces[p].push_back(uint32_t(t));
                if (area > 0) mQuadrics[p].addPlane(n / area, -dot(n / area, pa), area);
            }
        }
        lockBorders();
        for (uint32_t p = 0; p < mPointCount; ++p) queueFrom(p);

        const size_t original = alive;
        math::float3 low(std::numeric_limits<float>::max()), high(std::numeric_limits<float>::lowest());
        for (const auto &p : mPoints) {
            low = min(low, p);
            high = max(high, p);
        }
        const double limit = std::pow(double(length(high - low)) * 0.08, 2.0);
        size_t target = original / 2;
        double worst = 0;
        size_t emitted = original;
        while (!mQueue.empty() && mJob.result.levels.size() < 5) {
            if (mJob.cancelled.load(std::memory_order_relaxed)) {
                mJob.result = {};
                return;
            }
            const Candidate candidate = mQueue.top();
            mQueue.pop();
            if (candidate.cost > limit) break;
            if (mVersions[candidate.from] != candidate.fromVersion || mVersions[candidate.to] != candidate.toVersion)
                continue;
            const size_t removed = collapse(candidate.from, candidate.to);
            if (!removed) continue;
            worst = std::max(worst, candidate.cost);
            alive -= removed;
            if (alive <= target) {
                emit(std::sqrt(worst));
                emitted = alive;
                target = alive / 2;
                if (target < 12) break;
            }
        }
        if (alive * 5 < emitted * 4 && mJob.result.levels.size() < 5) emit(std::sqrt(worst));
    }

private:
    struct Candidate {
        double cost;
        uint32_t from, to, fromVersion, toVersion;
        bool operator<(const Candidate &o) const { return cost > o.cost; }
    };

    KineLodJob &mJob;
    std::vector<uint32_t> mPointOf;
    std::vector<math::float3> mPoints;
    uint32_t mPointCount = 0;
    std::vector<std::array<uint32_t, 3>> mTriangles;
    std::vector<uint32_t> mPrimitive;
    std::vector<uint8_t> mAlive;
    std::vector<std::vector<uint32_t>> mFaces;
    std::vector<KineQuadric> mQuadrics;
    std::vector<uint32_t> mVersions;
    std::vector<uint8_t> mBorder;
    std::priority_queue<Candidate> mQueue;

    uint32_t point(size_t triangle, int corner) const { return mPointOf[mTriangles[triangle][corner]]; }

    int cornerOf(size_t triangle, uint32_t p) const {
        for (int c = 0; c < 3; ++c)
            if (point(triangle, c) == p) return c;
        return -1;
    }

    void weld() {
        const size_t count = mJob.positions.size();
        mPointOf.resize(count);
        struct Hash {
            size_t operator()(const std::array<uint32_t, 3> &v) const {
                uint64_t h = 1469598103934665603ULL;
                for (uint32_t part : v) h = (h ^ part) * 1099511628211ULL;
                return size_t(h ^ (h >> 29));
            }
        };
        std::unordered_map<std::array<uint32_t, 3>, uint32_t, Hash> seen;
        seen.reserve(count);
        for (size_t i = 0; i < count; ++i) {
            const math::float3 p = mJob.positions[i] + math::float3(0.0f);
            std::array<uint32_t, 3> key;
            std::memcpy(key.data(), &p, sizeof(key));
            const auto [it, added] = seen.try_emplace(key, mPointCount);
            if (added) {
                mPoints.push_back(p);
                ++mPointCount;
            }
            mPointOf[i] = it->second;
        }
    }

    size_t sharedFaces(uint32_t a, uint32_t b) const {
        size_t shared = 0;
        for (uint32_t t : mFaces[a]) shared += mAlive[t] && cornerOf(t, b) >= 0;
        return shared;
    }

    void lockBorders() {
        mBorder.assign(mPointCount, 0);
        for (size_t t = 0; t < mTriangles.size(); ++t) {
            if (!mAlive[t]) continue;
            for (int c = 0; c < 3; ++c) {
                const uint32_t a = point(t, c), b = point(t, (c + 1) % 3);
                if (sharedFaces(a, b) == 2) continue;
                mBorder[a] = mBorder[b] = 1;
                const math::double3 pa(mPoints[a]), pb(mPoints[b]), pc(mPoints[point(t, (c + 2) % 3)]);
                const math::double3 edge = pb - pa;
                const math::double3 side = cross(edge, cross(edge, pc - pa));
                const double size = length(side);
                if (size <= 0) continue;
                const math::double3 n = side / size;
                const double w = dot(edge, edge) * 4.0;
                mQuadrics[a].addPlane(n, -dot(n, pa), w);
                mQuadrics[b].addPlane(n, -dot(n, pa), w);
            }
        }
    }

    void queueFrom(uint32_t from) {
        for (uint32_t t : mFaces[from]) {
            if (!mAlive[t]) continue;
            for (int c = 0; c < 3; ++c) {
                const uint32_t to = point(t, c);
                if (to != from) queue(from, to);
            }
        }
    }

    void queue(uint32_t from, uint32_t to) {
        if (mBorder[from] && (!mBorder[to] || sharedFaces(from, to) == 2)) return;
        KineQuadric q = mQuadrics[from];
        q.add(mQuadrics[to]);
        mQueue.push({q.error(mPoints[to]), from, to, mVersions[from], mVersions[to]});
    }

    size_t collapse(uint32_t from, uint32_t to) {
        std::array<std::pair<uint32_t, uint32_t>, 8> wedges;
        size_t wedgeCount = 0;
        for (uint32_t t : mFaces[from]) {
            if (!mAlive[t]) continue;
            const int target = cornerOf(t, to);
            if (target < 0) continue;
            const uint32_t a = mTriangles[t][cornerOf(t, from)], b = mTriangles[t][target];
            bool known = false;
            for (size_t i = 0; i < wedgeCount; ++i) {
                if (wedges[i].first != a) continue;
                if (wedges[i].second != b) return 0;
                known = true;
            }
            if (known) continue;
            if (wedgeCount == wedges.size()) return 0;
            if (dot(mJob.normals[a], mJob.normals[b]) < 0.3f) return 0;
            wedges[wedgeCount++] = {a, b};
        }
        if (!wedgeCount) return 0;
        const auto mapped = [&](uint32_t vertex) -> const uint32_t * {
            for (size_t i = 0; i < wedgeCount; ++i)
                if (wedges[i].first == vertex) return &wedges[i].second;
            return nullptr;
        };
        for (uint32_t t : mFaces[from]) {
            if (!mAlive[t] || cornerOf(t, to) >= 0) continue;
            const int c = cornerOf(t, from);
            if (!mapped(mTriangles[t][c])) return 0;
            const math::float3 p1 = mPoints[point(t, (c + 1) % 3)], p2 = mPoints[point(t, (c + 2) % 3)];
            const math::float3 before = cross(p1 - mPoints[from], p2 - mPoints[from]);
            const math::float3 after = cross(p1 - mPoints[to], p2 - mPoints[to]);
            if (dot(before, after) <= 0.25f * length(before) * length(after)) return 0;
        }
        size_t removed = 0;
        for (uint32_t t : mFaces[from]) {
            if (!mAlive[t]) continue;
            if (cornerOf(t, to) >= 0) {
                mAlive[t] = 0;
                ++removed;
                continue;
            }
            const int c = cornerOf(t, from);
            mTriangles[t][c] = *mapped(mTriangles[t][c]);
            mFaces[to].push_back(t);
        }
        mFaces[from].clear();
        auto &faces = mFaces[to];
        faces.erase(std::remove_if(faces.begin(), faces.end(), [this](uint32_t t) { return !mAlive[t]; }), faces.end());
        mQuadrics[to].add(mQuadrics[from]);
        ++mVersions[from];
        ++mVersions[to];
        std::vector<uint32_t> around;
        for (uint32_t t : faces)
            for (int c = 0; c < 3; ++c)
                if (point(t, c) != to) around.push_back(point(t, c));
        std::sort(around.begin(), around.end());
        around.erase(std::unique(around.begin(), around.end()), around.end());
        for (uint32_t p : around) {
            queue(to, p);
            queue(p, to);
        }
        return removed;
    }

    void emit(double error) {
        KineLodLevel level;
        level.error = float(error);
        level.whole.offset = uint32_t(mJob.result.indices.size());
        for (size_t r = 0; r < mJob.ranges.size(); ++r) {
            KineLodRange range;
            range.offset = uint32_t(mJob.result.indices.size());
            for (size_t t = 0; t < mTriangles.size(); ++t)
                if (mAlive[t] && mPrimitive[t] == r)
                    mJob.result.indices.insert(mJob.result.indices.end(), mTriangles[t].begin(), mTriangles[t].end());
            range.count = uint32_t(mJob.result.indices.size()) - range.offset;
            level.primitives.push_back(range);
        }
        level.whole.count = uint32_t(mJob.result.indices.size()) - level.whole.offset;
        mJob.result.levels.push_back(std::move(level));
    }
};

class KineLodWorker {
public:
    ~KineLodWorker() {
        {
            std::lock_guard<std::mutex> lock(mMutex);
            mStop = true;
            for (auto &job : mJobs) job->cancelled = true;
            if (mCurrent) mCurrent->cancelled = true;
        }
        mWake.notify_all();
        if (mThread.joinable()) mThread.join();
    }

    void submit(std::shared_ptr<KineLodJob> job) {
#ifdef __EMSCRIPTEN__
        execute(*job);
#else
        {
            std::lock_guard<std::mutex> lock(mMutex);
            mJobs.push_back(std::move(job));
            if (!mThread.joinable()) mThread = std::thread([this] { loop(); });
        }
        mWake.notify_one();
#endif
    }

private:
    std::mutex mMutex;
    std::condition_variable mWake;
    std::deque<std::shared_ptr<KineLodJob>> mJobs;
    std::shared_ptr<KineLodJob> mCurrent;
    std::thread mThread;
    bool mStop = false;

    static void execute(KineLodJob &job) {
        if (!job.cancelled) KineSimplifier(job).run();
        job.done.store(true, std::memory_order_release);
    }

    void loop() {
        for (;;) {
            {
                std::unique_lock<std::mutex> lock(mMutex);
                mCurrent.reset();
                mWake.wait(lock, [this] { return mStop || !mJobs.empty(); });
                if (mStop) return;
                mCurrent = std::move(mJobs.front());
                mJobs.pop_front();
            }
            execute(*mCurrent);
        }
    }
};
