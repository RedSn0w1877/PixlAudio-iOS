import Foundation
import Testing
import PixlFoundation
@testable import PixlNet

/// Cloud Studio fixtures. `Fixtures/cloud/` holds only byte-for-byte copies of the worker's golden examples
/// (`cloud/runpod-worker/schema/v1/examples/`; the worker's `ci/check_fixtures.py` and `ci/check-cloud-fixtures.sh`
/// both fail when they drift); `Fixtures/cloud-phone/` holds RunPod's own responses, and a bucket listing.
enum CloudFixtures {
    static func data(_ name: String, _ ext: String = "json") throws -> Data {
        let url = Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures/cloud-phone")
            ?? Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures/cloud")
        return try Data(contentsOf: try #require(url))
    }

    /// One of the worker's golden examples (never a hand-written stand-in).
    static func worker(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/cloud"))
        return try Data(contentsOf: url)
    }

    static func text(_ name: String, _ ext: String = "json") throws -> String {
        String(decoding: try data(name, ext), as: UTF8.self)
    }

    /// JSON with object keys sorted, `null` members dropped and numbers compared by value: the shape both sides must
    /// agree on (key order, spacing and explicit nulls are not part of the contract).
    static func canonical(_ data: Data) throws -> JSONValue {
        canonical(try JSONParser().parse(utf8: [UInt8](data)))
    }

    static func canonical(_ value: JSONValue) -> JSONValue {
        switch value {
        case .object(let object):
            var out = JSONObject()
            for member in object.members.sorted(by: { $0.key < $1.key }) where !member.value.isNull {
                out.append(member.key, canonical(member.value))
            }
            return .object(out)
        case .array(let items):
            return .array(items.map(canonical))
        case .number(let literal):
            return .number(Double(literal).map { $0 == $0.rounded() && abs($0) < 1e15 ? String(Int64($0)) : String($0) } ?? literal)
        default:
            return value
        }
    }

    /// An object without the members the phone has no use for.
    static func without(_ keys: Set<String>, _ value: JSONValue) -> JSONValue {
        guard case .object(let object) = value else { return value }
        var out = JSONObject()
        for member in object.members where !keys.contains(member.key) { out.append(member.key, member.value) }
        return .object(out)
    }

    /// The structure of a JSON value without its values: object keys (nulls dropped) and each value's kind; an array
    /// is the shape of its first element. Two bodies with the same shape use the same fields.
    static func shape(_ value: JSONValue) -> JSONValue {
        switch value {
        case .object(let object):
            var out = JSONObject()
            for member in object.members.sorted(by: { $0.key < $1.key }) where !member.value.isNull {
                out.append(member.key, shape(member.value))
            }
            return .object(out)
        case .array(let items):
            return .array(items.first.map { [shape($0)] } ?? [])
        case .number: return .string("number")
        case .string: return .string("string")
        case .bool: return .string("bool")
        default: return .string("null")
        }
    }

    /// Every worker example, by file name.
    static let workerInputs = ["job.input.process", "job.input.flac", "job.input.volume", "job.input.selftest",
                               "job.input.bench", "job.input.spatial", "job.input.spatial.combined"]
    static let workerResults = ["job.result.ok", "job.result.error", "job.result.poisoned", "job.result.spatial",
                                "job.result.spatial.exists", "job.result.spatial.partial"]
}

/// The phone's schema types against the worker's golden examples (design §2.3, §7.6): every example decodes, and
/// encodes back to the same JSON (so no field the worker sends is dropped), and the bodies the app builds have
/// exactly the shape of the worker's `run.request.json`.
@Suite struct CloudSchemaTests {
    static let jobKey = "6f1c2a9e-3b7d-4c11-9a0e-2d5f8b7c4e10"

    @Test(arguments: CloudFixtures.workerInputs)
    func workerInputsRoundTrip(_ name: String) throws {
        let data = try CloudFixtures.worker(name)
        let input = try CloudJSON.decode(CloudJobInput.self, from: data)
        #expect(input.v == CloudSchema.version)
        #expect(try CloudFixtures.canonical(try CloudJSON.encode(input)) == CloudFixtures.canonical(data))
    }

    @Test func workerRunRequestRoundTrips() throws {
        let data = try CloudFixtures.worker("run.request")
        let request = try CloudJSON.decode(CloudJobRequest.self, from: data)
        #expect(request.policy == CloudJobPolicy(ttl: 259_200_000, executionTimeout: 900_000))
        #expect(try CloudFixtures.canonical(try CloudJSON.encode(request)) == CloudFixtures.canonical(data))
        // run.request.json is job.input.process.json wrapped with the policy.
        let process = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.process"))
        #expect(request.input == process)
    }

    @Test(arguments: CloudFixtures.workerResults)
    func workerResultsRoundTrip(_ name: String) throws {
        let data = try CloudFixtures.worker(name)
        let result = try CloudJSON.decode(CloudJobResult.self, from: data)
        #expect(result.schema == CloudSchema.result && result.v == 1)
        #expect(CloudKeys.isValidJobKey(result.jobKey))
        #expect(try CloudFixtures.canonical(try CloudJSON.encode(result)) == CloudFixtures.canonical(data))
    }

    @Test func workerSelftestAndAttemptRoundTrip() throws {
        let selftestData = try CloudFixtures.worker("selftest.result")
        let selftest = try CloudJSON.decode(CloudSelftestResult.self, from: selftestData)
        #expect(selftest.isOK)
        #expect(selftest.agreedVersion == 1)
        #expect(selftest.models?["anvuew-bs-roformer-ft1"] == .loaded)
        #expect(selftest.models?["htdemucs_ft"] == .lazy)
        #expect(selftest.models?.values.allSatisfy(\.isAvailable) == true)
        #expect(selftest.versions?["runpod"] == "1.12.0")
        #expect(selftest.caps == CloudWorkerCaps(maxInputMB: 160, maxAudioS: 900, bestMaxAudioS: 480, maxBodyKB: 256,
                                                 hostsConfigured: 1))
        // The worker's defaults are the app's own limits.
        #expect(Int64(selftest.caps?.maxInputMB ?? 0) * 1_048_576 == CloudLimits.maxInputBytes)
        #expect(Int64(selftest.caps?.maxAudioS ?? 0) * 1000 == CloudLimits.maxDurationMs)
        #expect(Int64(selftest.caps?.bestMaxAudioS ?? 0) * 1000 == CloudLimits.bestQualityMaxDurationMs)
        // `library` and `host` (worker 1.1.0) are for the deploy's log; the phone doesn't read them.
        #expect(try CloudFixtures.canonical(try CloudJSON.encode(selftest))
            == CloudFixtures.without(["library", "host"], CloudFixtures.canonical(selftestData)))

        let attemptData = try CloudFixtures.worker("attempt")
        let attempt = try CloudJSON.decode(CloudAttempt.self, from: attemptData)
        #expect(attempt.attempts == 1)
        #expect(try CloudFixtures.canonical(try CloudJSON.encode(attempt)) == CloudFixtures.canonical(attemptData))
    }

    @Test func processInputDecodesFieldForField() throws {
        let input = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.process"))
        #expect(input.schema == "pixl.cloudstudio.job")
        #expect(input.op == "process")
        #expect(input.jobKey == Self.jobKey)
        #expect(input.client == CloudClientInfo(build: "1.0 (412)"))
        #expect(input.storage == "presigned")
        #expect(input.audio?.ext == "m4a")
        #expect(input.audio?.bytes == 7_712_345)
        #expect(input.audio?.durationMs == 241_000)
        #expect(input.audio?.get?.contains("/in/\(Self.jobKey).m4a?") == true)
        #expect(input.typedTasks == [.instrumental])
        #expect(input.separation?.quality == "standard")
        #expect(input.output?.codec == "aac")
        #expect(input.output?.kbps == 256)
        #expect(Set(input.output?.put.map { Array($0.keys) } ?? []) == ["instrumental", "manifest"])
        #expect(input.guard?.attemptPut.contains("attempt.json") == true)
        // A single song is a burst of one: the worker stops itself after it.
        #expect(input.policy == CloudJobInputPolicy(lastInBatch: true))
        #expect(input.isLastInBatch)
    }

    @Test func volumeAndBenchInputs() throws {
        let volume = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.volume"))
        #expect(volume.storage == "volume")
        #expect(volume.audio?.key == "in/\(Self.jobKey).m4a")
        #expect(volume.audio?.get == nil)
        #expect(volume.output?.put == nil)
        let bench = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.bench"))
        #expect(bench.op == "bench")
        #expect(bench.bench?.seconds == 240)
        #expect(bench.bench?.stages?.contains("separate") == true)
        let flac = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.flac"))
        #expect(flac.output?.codec == "flac" && flac.output?.kbps == nil)
        #expect(flac.audio?.ext == "flac" && flac.separation?.quality == "best")
        // `policy` is optional and false by default (the examples without it are jobs before a burst's last).
        #expect(flac.policy == nil && !flac.isLastInBatch)
        #expect(volume.policy == nil && bench.policy == nil)
    }

    @Test func okManifestDecodes() throws {
        let result = try CloudJSON.decode(CloudJobResult.self, from: CloudFixtures.worker("job.result.ok"))
        #expect(result.typedStatus == .ok)
        #expect(result.hasResults)
        #expect(result.error == nil && result.errorCode == nil)
        #expect(result.worker?.gpu == "NVIDIA L4")
        #expect(result.worker?.vramGB == 22.5)
        #expect(result.models?.stems4 == nil)
        #expect(result.input?.decodedSamples == 10_628_100)
        // The worker names the input it verified (its duplicate guard compares it too).
        #expect(result.input?.sha256 == "b66e21bfd056b5178586fbde94ebdb66c9ba669e7e4504f5da92f154ee9d28be")
        let process = try CloudJSON.decode(CloudJobInput.self, from: CloudFixtures.worker("job.input.process"))
        #expect(CloudImportCheck.manifestDescribesUpload(result, uploadedSHA256: process.audio?.sha256))
        let instrumental = try #require(result.outputs?["instrumental"])
        #expect(instrumental.key == "out/\(Self.jobKey)/instrumental.m4a")
        #expect(instrumental.sampleRate == 44_100)
        #expect(instrumental.samples == 10_628_100)
        #expect(result.timings?.coldStartMs == 18_400)
        #expect(result.timings?.totalMs == 19_400)
        #expect(!result.isDuplicate)
    }

    @Test func partialErrorAndPoisonedManifests() throws {
        let partial = try CloudJSON.decode(CloudJobResult.self, from: CloudFixtures.worker("job.result.spatial.partial"))
        #expect(partial.typedStatus == .partial)
        #expect(partial.hasResults)
        #expect(partial.outputs?["instrumental"] != nil)
        let error = try CloudJSON.decode(CloudJobResult.self, from: CloudFixtures.worker("job.result.error"))
        #expect(error.typedStatus == .error)
        #expect(!error.hasResults)
        #expect(error.errorCode == .inputMismatch)
        #expect(error.errorCode?.needsReupload == true)
        #expect(error.outputs?.isEmpty == true)
        #expect(error.input == nil)
        let poisoned = try CloudJSON.decode(CloudJobResult.self, from: CloudFixtures.worker("job.result.poisoned"))
        #expect(poisoned.errorCode == .poisoned)
        #expect(poisoned.errorCode?.isRetryable == false)
    }

    /// Worker 1.1.0 and older also wrote the lyrics fields; such a manifest may sit in the bucket for 30 days.
    @Test func anOlderWorkersManifestStillDecodes() throws {
        let json = """
        {"schema":"pixl.cloudstudio.result","v":1,"jobKey":"\(Self.jobKey)","status":"ok","error":null,"warnings":[],
         "models":{"separator":"s","stems4":null,"aligner":"qwen3-forced-aligner-0.6b","asr":null},
         "outputs":{"instrumental":{"key":"out/\(Self.jobKey)/instrumental.m4a","bytes":1,"sha256":"aa"}},
         "lyrics":{"key":"out/\(Self.jobKey)/lyrics.json","mode":"aligned","language":"ko","lines":4},
         "timings":{"separateMs":12100,"lyricsMs":2600,"totalMs":19400}}
        """
        let result = try CloudJSON.decode(CloudJobResult.self, from: Data(json.utf8))
        #expect(result.typedStatus == .ok && result.outputs?.count == 1)
        #expect(result.timings?.totalMs == 19_400)
    }

    @Test func unknownFieldsAndValuesAreTolerated() throws {
        let json = """
        {"schema":"pixl.cloudstudio.result","v":1,"jobKey":"k","status":"queued-later","futureField":{"a":[1,2]},
         "error":{"code":"SOMETHING_NEW","message":"x"},
         "worker":{"gpu":"X","newThing":true},"outputs":{"instrumental":{"key":"k","bytes":1,"sha256":"aa","extra":1}}}
        """
        let result = try CloudJSON.decode(CloudJobResult.self, from: Data(json.utf8))
        #expect(result.typedStatus == .error) // an unknown status is never imported
        #expect(result.errorCode == .internal) // an unknown code reads as INTERNAL (the schema's rule)
        #expect(result.worker?.gpu == "X")
        #expect(result.outputs?["instrumental"]?.samples == nil)
    }

    /// The body the app builds uses exactly the fields of the worker's example: nothing missing, nothing extra.
    @Test func builtRequestHasTheWorkerExampleShape() throws {
        var record = CloudJobRecord(jobKey: Self.jobKey, songId: "f:root/a.m4a", title: "A", artist: "B", batchId: "b",
                                    tasks: [.instrumental], quality: .standard, createdAtMs: 0)
        record.inputExt = "m4a"
        record.sha256 = "b66e21bfd056b5178586fbde94ebdb66c9ba669e7e4504f5da92f154ee9d28be"
        record.bytes = 7_712_345
        record.durationMs = 241_000
        let presign: CloudPresign = { method, key, seconds in
            "https://0123456789abcdef0123456789abcdef.r2.cloudflarestorage.com/pixl-cloud-studio/\(key)?X-Amz-Expires=\(seconds)&X-Amz-Signature=\(method.rawValue)"
        }
        // The example is a single song, so the last (only) job of its burst.
        let request = try #require(CloudJobBuilder.request(for: record, build: "1.0 (412)",
                                                           lastInBatch: true, presign: presign))
        let built = try JSONParser().parse(utf8: [UInt8](try CloudJSON.encode(request)))
        let example = try JSONParser().parse(utf8: [UInt8](try CloudFixtures.worker("run.request")))
        #expect(CloudFixtures.shape(built) == CloudFixtures.shape(example))
        #expect(built["input"]?["policy"]?["last_in_batch"]?.boolValue == true)
        // A job before a burst's last sends no `input.policy` at all; RunPod's own `policy` stays.
        let earlier = try JSONParser().parse(utf8: [UInt8](try CloudJSON.encode(request.markingLastInBatch(false))))
        #expect(earlier["input"]?["policy"] == nil)
        #expect(earlier["policy"]?["ttl"]?.int64Value == 259_200_000)
        // Every URL ends in the object the worker expects for its slot.
        let put = try #require(request.input.output?.put)
        #expect(put["instrumental"]?.contains("/out/\(Self.jobKey)/instrumental.m4a?") == true)
        #expect(put["manifest"]?.contains("/out/\(Self.jobKey)/manifest.json?") == true)
        #expect(request.input.audio?.get?.contains("/in/\(Self.jobKey).m4a?") == true)
    }

    @Test func selftestBodyMatchesTheWorkerExample() throws {
        let body = try JSONParser().parse(utf8: [UInt8](try CloudJSON.encode(CloudOpRequest(op: .selftest, build: "1.0 (412)"))))
        let example = try JSONParser().parse(utf8: [UInt8](try CloudFixtures.worker("job.input.selftest")))
        // The app adds `client` (optional in the schema); the rest is the example.
        #expect(body["input"]?["schema"] == example["schema"])
        #expect(body["input"]?["v"]?.int64Value == example["v"]?.int64Value)
        #expect(body["input"]?["op"] == example["op"])
        #expect(body["input"]?["audio"] == nil)
        #expect(body["input"]?["client"]?["app"]?.stringValue == "pixlaudio-ios")
    }

    @Test func errorCodesCoverTheWorkerList() {
        let names = Set(CloudErrorCode.allCases.map(\.rawValue))
        // The worker schema's "Known v1 codes".
        #expect(names == ["BAD_SCHEMA", "UNSUPPORTED_VERSION", "BAD_OP", "BAD_URL", "INPUT_TOO_LARGE", "INPUT_MISMATCH",
                          "INPUT_MISSING", "DOWNLOAD_FAILED", "TOO_LONG", "UNSUPPORTED_FORMAT", "DECODE_FAILED", "GPU_OOM",
                          "DEADLINE", "UPLOAD_FAILED", "POISONED", "INTERNAL"])
        #expect(!CloudErrorCode.poisoned.isRetryable)
        #expect(CloudErrorCode.gpuOOM.isRetryable)
        #expect(CloudErrorCode.downloadFailed.isRetryable)
        #expect(CloudTask.stems4.outputSlots == ["drums", "bass", "other"])
    }

    @Test func modelAvailabilityReadsBoolsAndLazy() throws {
        let json = #"{"a":true,"b":false,"c":"lazy","d":"warming"}"#
        let models = try JSONDecoder().decode([String: CloudModelAvailability].self, from: Data(json.utf8))
        #expect(models == ["a": .loaded, "b": .missing, "c": .lazy, "d": .other("warming")])
        #expect(models["b"]?.isAvailable == false && models["c"]?.isAvailable == true)
    }
}
