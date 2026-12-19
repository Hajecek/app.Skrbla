//
//  VoiceMessageTests.swift
//  SkrblaTests
//

import Testing
@testable import Skrbla

struct VoiceMessageTests {
    @Test func waveKeepsLoudestPlaces() {
        #expect(resampledWave([0, 1, 0, 0.5], count: 2) == [1, 0.5])
        #expect(resampledWave([0.2, 0.8], count: 4) == [0.2, 0.2, 0.8, 0.8])
        #expect(resampledWave([], count: 3) == [0, 0, 0])
    }

    @Test func levelIsClamped() {
        #expect(LevelMeter.level(rms: 0) == 0)
        #expect(LevelMeter.level(rms: 0.001) == 0)
        #expect(LevelMeter.level(rms: 1) == 1)
    }

    @Test func deleteTimelineInterpolatesAndHoldsEnds() {
        let keys: [(time: Double, value: Double)] = [(1, 10), (2, 20)]
        #expect(DeleteTimeline.value(keys, at: 0) == 10)
        #expect(DeleteTimeline.value(keys, at: 1.5) == 15)
        #expect(DeleteTimeline.value(keys, at: 3) == 20)
    }

    @Test func timeHasTwoDigitSeconds() {
        #expect(voiceTime(6.9) == "0:06")
        #expect(voiceTime(75) == "1:15")
    }
}
