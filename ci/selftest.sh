#!/bin/bash
# Temporary: builds for the simulator, runs the in-app self test and saves a
# screenshot sheet to the stage1-shots branch. Test branch only.
set -uo pipefail
cd "$1"

# Fix a mistyped RFC 7636 test value and add checks for the latest fixes.
perl -0pi -e 's/JU1r1wW1/JU1p1r_wW1/; s/(\n[ \t]*check\(player\.isPlaying, "interruption\.resumes"\))/$1\n        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: session, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])\n        await wait(0.6)\n        player.pause()\n        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: session, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue, AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue])\n        await wait(0.6)\n        check(!player.isPlaying, "interruption.userPauseWins")\n        NotificationCenter.default.post(name: AVAudioSession.mediaServicesWereResetNotification, object: session)\n        await wait(0.6)\n        check(!player.isPlaying, "reset.stops")\n        player.play()\n        await wait(1.5)\n        check(player.isPlaying && player.progress.elapsed > 0.5, "reset.playsAgain", "elapsed=\\(player.progress.elapsed)")/; s/(\n[ \t]*check\(library\.records\.count == 2)/\n        check(!player.isPlaying, "delete.lastStaysPaused")$1/' Soundo/SelfTest.swift

UDID=$(xcrun simctl list devices available | grep -E '^ +iPhone' | tail -n 1 | sed -E 's/.*\(([0-9A-F-]{36})\).*/\1/')
echo "SELFTEST device: $(xcrun simctl list devices available | grep "$UDID")"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b > /dev/null

if ! xcodebuild -project Soundo.xcodeproj -scheme Soundo -configuration Debug -sdk iphonesimulator \
    -destination "id=$UDID" -derivedDataPath /tmp/soundo-sim build > /tmp/sim-build.log 2>&1; then
  grep -E 'error:' /tmp/sim-build.log | head -30
  tail -30 /tmp/sim-build.log
  exit 1
fi

xcrun simctl install "$UDID" /tmp/soundo-sim/Build/Products/Debug-iphonesimulator/Soundo.app
( sleep 300; xcrun simctl terminate "$UDID" com.kkaixzz.soundo ) > /dev/null 2>&1 &
WATCHDOG=$!
xcrun simctl launch --console-pty "$UDID" com.kkaixzz.soundo -selftest | grep --line-buffered SELFTEST | tee /tmp/selftest.log
kill $WATCHDOG 2>/dev/null

DATA=$(xcrun simctl get_app_container "$UDID" com.kkaixzz.soundo data)
if [ -f "$DATA/Documents/shots.png" ]; then
  cp "$DATA/Documents/shots.png" /tmp/shots.png
  BLOB=$(git hash-object -w /tmp/shots.png)
  TREE=$(printf '100644 blob %s\tshots.png\n' "$BLOB" | git mktree)
  COMMIT=$(git -c user.name=ci -c user.email=ci@users.noreply.github.com commit-tree "$TREE" -m 'Simulator screenshots')
  git push -f origin "$COMMIT:refs/heads/stage1-shots" 2>&1 | sed 's/^/SELFTEST push: /'
fi

if grep -q 'SELFTEST done failures=0' /tmp/selftest.log; then
  echo 'SELFTEST RESULT: OK'
else
  echo 'SELFTEST RESULT: FAILED'
  exit 1
fi
