-- Lume | Advanced Roblox runtime conformance suite
-- Exactly five independent behavioral probes. These are compatibility checks,
-- not executor-specific fingerprints. Every probe uses private temporary data.

local function emit(name, detected)
    if detected then
        print("DTC = Detected | " .. name)
    else
        print("Pass = Passed the test | " .. name)
    end
end

local function run(name, callback)
    local ok, detected = pcall(callback)
    emit(name, not ok or detected == true)
end

-- 1. DataModel service identity, class ancestry, and hierarchy agreement.
run("ServiceIdentityAndDataModelGraph", function()
    local serviceA = game:GetService("ReplicatedStorage")
    local serviceB = game:GetService("ReplicatedStorage")
    local occurrences = 0

    for _, child in ipairs(game:GetChildren()) do
        if child == serviceA then
            occurrences += 1
        end
    end

    return typeof(serviceA) ~= "Instance"
        or serviceA ~= serviceB
        or not serviceA:IsA("Instance")
        or serviceA.ClassName ~= "ReplicatedStorage"
        or serviceA.Name ~= "ReplicatedStorage"
        or serviceA.Parent ~= game
        or not serviceA:IsDescendantOf(game)
        or occurrences ~= 1
end)

-- 2. Attribute storage, enumeration, removal, and change-signal behavior.
run("AttributeStateAndSignalSemantics", function()
    local object = Instance.new("Folder")
    local changes = 0
    local connection

    local ok, failed = pcall(function()
        connection = object:GetAttributeChangedSignal("LumeProbe"):Connect(function()
            changes += 1
        end)

        object:SetAttribute("LumeProbe", "alpha")
        local first = object:GetAttribute("LumeProbe") == "alpha"
        local listed = object:GetAttributes().LumeProbe == "alpha"

        object:SetAttribute("LumeProbe", 37)
        local second = object:GetAttribute("LumeProbe") == 37

        object:SetAttribute("LumeProbe", nil)
        local removed = object:GetAttribute("LumeProbe") == nil
            and object:GetAttributes().LumeProbe == nil

        task.wait()

        return not first or not listed or not second or not removed or changes ~= 3
    end)

    if connection then connection:Disconnect() end
    object:Destroy()

    if not ok then error(failed) end
    return failed
end)

-- 3. DescendantAdded/DescendantRemoving lifecycle and event identity.
run("DescendantEventLifecycle", function()
    local root = Instance.new("Folder")
    local branch = Instance.new("Folder")
    local leaf = Instance.new("Folder")
    local added, removed = nil, nil
    local addConnection, removeConnection

    local ok, failed = pcall(function()
        branch.Parent = root

        addConnection = root.DescendantAdded:Connect(function(instance)
            if instance == leaf then added = instance end
        end)

        removeConnection = root.DescendantRemoving:Connect(function(instance)
            if instance == leaf then removed = instance end
        end)

        leaf.Parent = branch
        task.wait()

        local addValid = added == leaf and leaf:IsDescendantOf(root)
        leaf.Parent = nil
        task.wait()

        local removeValid = removed == leaf and not leaf:IsDescendantOf(root)
        return not addValid or not removeValid
    end)

    if addConnection then addConnection:Disconnect() end
    if removeConnection then removeConnection:Disconnect() end
    leaf:Destroy()
    branch:Destroy()
    root:Destroy()

    if not ok then error(failed) end
    return failed
end)

-- 4. Clone/Archivable semantics, deep hierarchy preservation, and attribute
-- independence. A non-Archivable child must be omitted from the clone.
run("CloneArchivableAndDeepCopySemantics", function()
    local source = Instance.new("Folder")
    local included = Instance.new("Folder")
    local excluded = Instance.new("Folder")
    local copy

    local ok, failed = pcall(function()
        source.Name = "LumeSource"
        source:SetAttribute("Marker", "original")

        included.Name = "Included"
        included:SetAttribute("Depth", 2)
        included.Parent = source

        excluded.Name = "Excluded"
        excluded.Archivable = false
        excluded.Parent = source

        copy = source:Clone()

        local clonedChild = copy and copy:FindFirstChild("Included")
        local valid = copy ~= nil
            and copy ~= source
            and copy.Parent == nil
            and copy.Name == source.Name
            and copy:GetAttribute("Marker") == "original"
            and clonedChild ~= nil
            and clonedChild ~= included
            and clonedChild:GetAttribute("Depth") == 2
            and copy:FindFirstChild("Excluded") == nil

        if copy then copy:SetAttribute("Marker", "clone") end

        local independent = source:GetAttribute("Marker") == "original"
            and copy ~= nil
            and copy:GetAttribute("Marker") == "clone"

        return not valid or not independent
    end)

    if copy then copy:Destroy() end
    source:Destroy()

    if not ok then error(failed) end
    return failed
end)

-- 5. Scheduler phase ordering. task.spawn must begin its callback before
-- returning; task.defer must not run inline and must run after the current
-- thread yields. No wall-clock thresholds or random values are used.
run("TaskSchedulerPhaseOrdering", function()
    local order = {}

    task.spawn(function()
        order[#order + 1] = "spawn"
    end)

    order[#order + 1] = "sync"

    task.defer(function()
        order[#order + 1] = "defer"
    end)

    local deferWasInline = order[3] == "defer"
    order[#order + 1] = "tail"

    task.wait()

    return order[1] ~= "spawn"
        or order[2] ~= "sync"
        or order[3] ~= "tail"
        or deferWasInline
        or order[4] ~= "defer"
        or #order ~= 4
end)
