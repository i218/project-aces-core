package vsc.render;

/** Short-lived horizontal forecast from movement already accepted by the game server. */
final class ServerAircraftPrediction {
    private static final long MAX_AGE_NS = 250_000_000L;
    private static final double LOOKAHEAD_SECONDS = 0.10;
    private static final double MAX_ADVANCE_TILES = 2 * RayLoadingPlan.CHUNK;

    record Forecast(double x, double y, double vx, double vy, double leadTiles, boolean reset) {}

    private long stamp;
    private long receivedAt;
    private double x, y, vx, vy;
    private boolean initialized, moving;

    Forecast sample(long packetStamp, long now, double x, double y, double vx, double vy, boolean authorized) {
        if (!Double.isFinite(x) || !Double.isFinite(y) || Math.abs(x) > 260000 || Math.abs(y) > 260000) {
            initialized = false;
            moving = false;
            return null;
        }
        double speed = Math.hypot(vx, vy);
        boolean validVelocity = speed <= 2000;
        boolean fresh = initialized && packetStamp > stamp;
        boolean reset = false;
        if (initialized) {
            double distance = Math.hypot(x - this.x, y - this.y);
            double elapsed = Math.min(.25, ((double) packetStamp - stamp) * .001);
            double maximumSpeed = Math.max(Math.hypot(this.vx, this.vy), validVelocity ? speed : 0);
            reset = packetStamp < stamp || (!fresh && distance > .05)
                || (fresh && distance > Math.max(32, maximumSpeed * elapsed + 12));
        }
        if (reset || !authorized) moving = false;
        else if (fresh) moving = validVelocity && speed > 1;
        if (!initialized || fresh || reset) {
            receivedAt = now;
            this.vx = validVelocity ? vx : 0;
            this.vy = validVelocity ? vy : 0;
        }
        initialized = true;
        stamp = packetStamp;
        this.x = x;
        this.y = y;
        long age = now - receivedAt;
        if (!moving || age < 0 || age >= MAX_AGE_NS) return new Forecast(x, y, 0, 0, 0, reset);
        double advance = Math.min(MAX_ADVANCE_TILES, Math.hypot(this.vx, this.vy)
            * Math.min(MAX_AGE_NS * 1e-9, age * 1e-9 + LOOKAHEAD_SECONDS));
        return new Forecast(x, y, this.vx, this.vy, advance, reset);
    }
}
