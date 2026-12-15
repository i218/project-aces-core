require "VSC/DetachedAdapter"
Events.OnClientCommand.Add(function(module,command,person,args)
    if module~='VSCDetached' or type(args)~='table' or not person then return end
    if command=='steer' then VSC.DetachedAdapter.steer(person,args.turn,args.drive)
    elseif command=='deploy' then VSC.DetachedAdapter.deployPersonal(person)
    elseif command=='transferFailed' then
        local job=VSC.DetachedAdapter.jobs[args.token]
        if job and job.person==person then VSC.DetachedAdapter.cancel(job) end
    end
end)
