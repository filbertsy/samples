-- Lume environment conformance probes
-- Five independent, read-only checks. Each probe creates only local temporary
-- Instances/connections and cleans them up. A DTC result means the tested
-- Roblox behavior is missing or observably non-conformant.

local function report(testName, detected)
    if detected then
        print("DTC = Detected | " .. testName)
    else
        print("Pass = Passed the test | " .. testName)
    end
end

local function safely(testName, probe)
    local ok, detected = pcall(probe)
    report(testName, not ok or detected == true)
end

-- 1. Service identity and hierarchy semantics.
-- GetService must return the canonical service, and its parent/ancestry must
-- agree with the DataModel hierarchy.
safely("CanonicalServiceAncestry", function()
    local first = game:GetService("ReplicatedStorage")
    local second = game:GetService("ReplicatedStorage")
    return first ~= second
        or first.Name ~= "ReplicatedStorage"
        or first.Parent ~= game
        or not first:IsDescendantOf(game)
end)

-- 2. Instance ancestry and property-change signal semantics.
-- Uses private temporary Instances; no existing game objects are changed.
safely("InstanceAncestryAndPropertySignal", function()
    local folder = Instance.new("Folder")
    local child = Instance.new("Folder")
    local fired = false

    local ok, result = pcall(function()
        child.Parent = folder
        local connection = child:GetPropertyChangedSignal("Name"):Connect(function()
            fired = true
        end)

        child.Name = "LumeProbe"
        local valid = child.Parent == folder
            and child:IsDescendantOf(folder)
            and fired == true

        connection:Disconnect()
        return not valid
    end)

    child:Destroy()
    folder:Destroy()
    if not ok then
        error(result)
    end
    return result
end)

-- 3. RBXScriptSignal connection lifecycle.
-- A disconnected callback must not run, while a live callback must run once.
safely("SignalConnectionLifecycle", function()
    local bindable = Instance.new("BindableEvent")
    local liveCalls = 0
    local disconnectedCalls = 0

    local ok, result = pcall(function()
        local live = bindable.Event:Connect(function()
            liveCalls += 1
        end)
        local dead = bindable.Event:Connect(function()
            disconnectedCalls += 1
        end)

        dead:Disconnect()
        bindable:Fire()
        live:Disconnect()

        return liveCalls ~= 1 or disconnectedCalls ~= 0
    end)

    bindable:Destroy()
    if not ok then
        error(result)
    end
    return result
end)

-- 4. CFrame basis-vector and round-trip consistency.
-- Checks engine-style rigid transform composition without relying on a
-- hard-coded floating-point representation.
safely("CFrameRigidTransformConsistency", function()
    local a = CFrame.new(3, -2, 7) * CFrame.Angles(0.37, -1.1, 0.62)
    local point = Vector3.new(1.25, -4.5, 2.75)
    local roundTrip = a:PointToObjectSpace(a:PointToWorldSpace(point))
    local right, up, back = a.RightVector, a.UpVector, a.ZVector
    local tolerance = 1e-4

    local function near(x, y)
        return math.abs(x - y) <= tolerance
    end

    local basisValid = near(right:Dot(up), 0)
        and near(right:Dot(back), 0)
        and near(up:Dot(back), 0)
        and near(right.Magnitude, 1)
        and near(up.Magnitude, 1)
        and near(back.Magnitude, 1)

    local roundTripValid = (roundTrip - point).Magnitude <= tolerance
    return not basisValid or not roundTripValid
end)

-- 5. task.defer scheduler ordering.
-- Deferred work must not execute inline, and must execute after the current
-- thread yields. This probe does not wait on wall-clock time.
safely("DeferredTaskScheduling", function()
    local state = 0
    local completed = false

    task.defer(function()
        if state == 1 then
            completed = true
        end
    end)

    -- If defer ran synchronously, this assignment happens too late.
    state = 1
    task.wait()

    return not completed
end)
