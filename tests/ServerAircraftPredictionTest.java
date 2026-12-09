package vsc.render;

import java.util.Set;

/** Run against the packaged Bridge JAR. This test needs no game or graphics. */
public class ServerAircraftPredictionTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        var predictor = new ServerAircraftPrediction();
        long now = 10_000_000_000L;
        var initial = predictor.sample(1000, now, 800, 800, 80, 0, true);
        check(initial.leadTiles() == 0, "new owner must wait for a fresh packet");
        var accepted = predictor.sample(1100, now += 100_000_000, 808, 800, 80, 0, true);
        check(accepted.leadTiles() == 8 && accepted.vx() == 80, "first fresh prediction");
        var later = predictor.sample(1100, now + 120_000_000, 808, 800, 0, 500, true);
        check(later.leadTiles() == 16 && later.vx() == 80 && later.vy() == 0,
            "bounded prediction must use the accepted velocity");
        var stale = predictor.sample(1100, now + 250_000_000, 808, 800, 80, 0, true);
        check(stale.leadTiles() == 0 && stale.vx() == 0, "expired prediction");

        var cone = new RayLoadingPlan();
        var base = Set.copyOf(cone.update(accepted.x(), accepted.y(), accepted.vx(), accepted.vy(), 96, 288));
        var extended = cone.update(later.x(), later.y(), later.vx(), later.vy(), 96, 288, later.leadTiles());
        check(extended.containsAll(base) && extended.size() > base.size(), "keep the real cone and extend its tip");
        check(extended.contains(RayLoadingPlan.key(101, 100)), "keep the last known position covered");

        now += 300_000_000;
        var stopped = predictor.sample(1200, now, 816, 800, 0, 0, true);
        check(stopped.leadTiles() == 0, "stop in an accepted snapshot");
        var turned = predictor.sample(1300, now += 100_000_000, 816, 808, 0, 80, true);
        check(!turned.reset() && turned.vx() == 0 && turned.vy() == 80, "fresh heading wins");
        var blocked = predictor.sample(1300, now + 1, 816, 808, 0, 80, false);
        check(blocked.leadTiles() == 0, "authority loss or loading wait drops prediction");
        var resumed = predictor.sample(1300, now + 2, 816, 808, 0, 80, true);
        check(resumed.leadTiles() == 0, "must not resume using the pre-wait packet");

        var teleported = predictor.sample(1300, now + 3, 5000, 8000, 0, 80, true);
        check(teleported.reset() && teleported.leadTiles() == 0, "scripted relocation drops history");
        var spatialCut = predictor.sample(1400, now += 100_000_000, 800, 5000, 80, 0, true);
        check(spatialCut.reset() && spatialCut.leadTiles() == 0, "network relocation drops history");
        var older = predictor.sample(1200, now + 1, 800, 5000, 80, 0, true);
        check(older.reset() && older.leadTiles() == 0, "old packet cannot trigger lead");
        check(predictor.sample(1500, now + 2, Double.NaN, 0, 80, 0, true) == null, "reject invalid position");
        predictor.sample(1600, now + 3, 800, 800, 0, 0, true);
        var invalid = predictor.sample(1700, now + 4, 800, 800, Double.POSITIVE_INFINITY, 0, true);
        check(invalid.leadTiles() == 0, "reject invalid velocity");
        System.out.println("PASS Server aircraft forecast and ray coverage");
    }

}
