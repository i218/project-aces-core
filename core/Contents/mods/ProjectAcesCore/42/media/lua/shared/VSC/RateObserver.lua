require "VSC/Math"
local M=VSC.Math
VSC.RateObserver={windowSeconds=.04,maxGapSeconds=.1}
local O=VSC.RateObserver
-- State belongs to a particular reader/body, never a numeric vehicle ID.
-- World-space quaternion change is averaged before projecting into the CURRENT body basis.
function O.step(previous,q,dt,owner)
    if not previous or previous.owner~=owner or not M.finite(dt) or dt<=0 or dt>O.maxGapSeconds then
        return M.v(),{owner=owner,anchor=q,elapsed=0,world=M.v()}
    end
    local elapsed=previous.elapsed+dt
    local state={owner=owner,anchor=previous.anchor,elapsed=elapsed,world=previous.world}
    if elapsed+1e-9>=O.windowSeconds then
        state.world=M.scale(M.rotationVector(M.multiply(q,M.conjugate(previous.anchor))),1/elapsed)
        state.anchor=q;state.elapsed=0
    end
    return M.rotate(M.conjugate(q),state.world),state
end
return O
