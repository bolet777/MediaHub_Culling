import CullingMedia
@testable import MediaHubCulling
import XCTest

final class ContentSearchAnalysisPresentationTests: XCTestCase {
  private func assertPresentation(
    _ input: ContentSearchAnalysisPresentation.Input,
    equals expected: ContentSearchAnalysisPresentation,
    file: StaticString = #filePath,
    line: UInt = #line
  ) {
    let got = ContentSearchAnalysisPresentation.make(from: input)
    XCTAssertEqual(got, expected, file: file, line: line)
    XCTAssertEqual(got?.primaryStatusText, expected.primaryStatusText, file: file, line: line)
    XCTAssertEqual(got?.accessibilityLabel, expected.accessibilityLabel, file: file, line: line)
  }

  func testModelUnavailableAndOffline() {
    var input = baseInput()
    input.modelReady = false
    assertPresentation(input, equals: .modelUnavailable)
    input.modelReady = true
    input.libraryOnline = false
    assertPresentation(input, equals: .libraryOffline)
  }

  func testNotStartedAndComplete() {
    var input = baseInput()
    input.remainingInView = 12
    assertPresentation(input, equals: .notStarted(remaining: 12))
    XCTAssertTrue(
      ContentSearchAnalysisPresentation.make(from: input)!.primaryStatusText.contains("12")
    )
    XCTAssertFalse(
      ContentSearchAnalysisPresentation.make(from: input)!.primaryStatusText.contains("%")
    )
    input.remainingInView = 0
    assertPresentation(input, equals: .complete)
  }

  func testAutoStartPending() {
    var input = baseInput()
    input.remainingInView = 5
    input.autoStartSecondsRemaining = 30
    assertPresentation(input, equals: .autoStartPending(secondsRemaining: 30))
    XCTAssertTrue(
      ContentSearchAnalysisPresentation.make(from: input)!.showsAutoStartCancelButton
    )
    input.autoStartSecondsRemaining = 0
    assertPresentation(input, equals: .autoStartPending(secondsRemaining: nil))
  }

  func testRunningETAUnavailableAndCapped() {
    var input = baseInput()
    input.indexingPhase = .running(completed: 2, total: 10)
    input.eta = .unavailable
    assertPresentation(input, equals: .running(done: 2, total: 10, eta: .unavailable))
    XCTAssertTrue(
      ContentSearchAnalysisPresentation.make(from: input)!.primaryStatusText.contains("Estimation indisponible")
    )
    input.eta = .cappedBeyond24Hours
    assertPresentation(input, equals: .running(done: 2, total: 10, eta: .cappedBeyond24Hours))
    XCTAssertTrue(
      ContentSearchAnalysisPresentation.make(from: input)!.primaryStatusText.contains("Plus de 24 h")
    )
  }

  func testPausedUserAndSystem() {
    var input = baseInput()
    input.userPaused = true
    input.progressSnapshot = (3, 9)
    assertPresentation(input, equals: .pausedByUser(done: 3, total: 9))
    input.userPaused = false
    input.systemPauseReason = .batteryLow
    input.progressSnapshot = (3, 9)
    assertPresentation(
      input,
      equals: .systemCondition(reason: .batteryLow, running: false, done: 3, total: 9)
    )
    input.systemPauseReason = nil
    input.indexingPhase = .running(completed: 1, total: 4)
    input.systemThrottleReason = .thermalFair
    assertPresentation(
      input,
      equals: .systemCondition(reason: .thermalFair, running: true, done: 1, total: 4)
    )
  }

  func testETAFormattingFrench() {
    XCTAssertEqual(ContentSearchAnalysisETA.from(estimatedSeconds: nil), .unavailable)
    XCTAssertEqual(
      ContentSearchAnalysisETA.from(estimatedSeconds: ContentSearchAnalysisETA.maxDisplaySeconds + 1),
      .cappedBeyond24Hours
    )
    let phrase = ContentSearchText.Analysis.etaPhrase(seconds: 3900)
    XCTAssertTrue(phrase.contains("h"))
  }

  private func baseInput() -> ContentSearchAnalysisPresentation.Input {
    ContentSearchAnalysisPresentation.Input(
      contentSearchActive: true,
      modelReady: true,
      libraryOnline: true,
      userPaused: false,
      autoAnalyzeEnabled: true,
      autoStartSecondsRemaining: nil,
      indexingPhase: .idle,
      systemPauseReason: nil,
      systemThrottleReason: nil,
      progressSnapshot: nil,
      remainingInView: nil,
      eta: .unavailable
    )
  }
}