local httpService = game:GetService('HttpService');
local SaveManager = {};

SaveManager.Folder = 'elisium/rivals';
SaveManager.Ignore = {};

SaveManager.Parser = {
    Toggle = {
        Save = function(idx, object)
            return { type = 'Toggle', idx = idx, value = object.Value };
        end,
        Load = function(idx, data)
            local toggle = SaveManager.Library and SaveManager.Library.Toggles[idx];
            if toggle then
                toggle:SetValue(data.value);
            end;
        end,
    },
    Slider = {
        Save = function(idx, object)
            return { type = 'Slider', idx = idx, value = tostring(object.Value) };
        end,
        Load = function(idx, data)
            local option = SaveManager.Library and SaveManager.Library.Options[idx];
            if option then
                option:SetValue(data.value);
            end;
        end,
    },
    Dropdown = {
        Save = function(idx, object)
            return { type = 'Dropdown', idx = idx, value = object.Value, multi = object.Multi };
        end,
        Load = function(idx, data)
            local option = SaveManager.Library and SaveManager.Library.Options[idx];
            if option then
                option:SetValue(data.value);
            end;
        end,
    },
    ColorPicker = {
        Save = function(idx, object)
            return { type = 'ColorPicker', idx = idx, value = object.Value:ToHex(), transparency = object.Transparency };
        end,
        Load = function(idx, data)
            local option = SaveManager.Library and SaveManager.Library.Options[idx];
            if option then
                option:SetValueRGB(Color3.fromHex(data.value), data.transparency);
            end;
        end,
    },
    KeyPicker = {
        Save = function(idx, object)
            return { type = 'KeyPicker', idx = idx, mode = object.Mode, key = object.Value };
        end,
        Load = function(idx, data)
            local option = SaveManager.Library and SaveManager.Library.Options[idx];
            if option then
                option:SetValue({ data.key, data.mode });
            end;
        end,
    },
    Input = {
        Save = function(idx, object)
            return { type = 'Input', idx = idx, text = object.Value };
        end,
        Load = function(idx, data)
            local option = SaveManager.Library and SaveManager.Library.Options[idx];
            if option and type(data.text) == 'string' then
                option:SetValue(data.text);
            end;
        end,
    },
};

function SaveManager:SetLibrary(library)
    self.Library = library;
end;

function SaveManager:SetIgnoreIndexes(list)
    for _, key in next, list do
        self.Ignore[key] = true;
    end;
end;

function SaveManager:IgnoreThemeSettings()
    self:SetIgnoreIndexes({
        'BackgroundColor', 'MainColor', 'AccentColor', 'OutlineColor', 'FontColor', 'GradientColor', 'OverlayGlowColor',
        'ThemeManager_ThemeList', 'ThemeManager_CustomThemeList', 'ThemeManager_CustomThemeName',
    });
end;

function SaveManager:SetFolder(folder)
    self.Folder = folder;
    self:BuildFolderTree();
end;

function SaveManager:BuildFolderTree()
    local paths = {};
    local parts = self.Folder:split('/');
    for idx = 1, #parts do
        paths[#paths + 1] = table.concat(parts, '/', 1, idx);
    end;
    paths[#paths + 1] = self.Folder .. '/themes';
    paths[#paths + 1] = self.Folder .. '/settings';
    for i = 1, #paths do
        local str = paths[i];
        if not isfolder(str) then
            pcall(makefolder, str);
        end;
    end;
end;

function SaveManager:Save(name)
    if not name or name == '' then
        return false, 'no config file is selected';
    end;

    local fullPath = self.Folder .. '/settings/' .. name .. '.json';
    local data = { objects = {} };

    for idx, toggle in next, self.Library.Toggles do
        if self.Ignore[idx] or not self.Parser[toggle.Type] then
            continue;
        end;
        data.objects[#data.objects + 1] = self.Parser[toggle.Type].Save(idx, toggle);
    end;

    for idx, option in next, self.Library.Options do
        if self.Ignore[idx] or not self.Parser[option.Type] then
            continue;
        end;
        data.objects[#data.objects + 1] = self.Parser[option.Type].Save(idx, option);
    end;

    if self.Library.GetWindowSize then
        local x, y = self.Library:GetWindowSize();
        data.ui_size = { x, y };
    end

    do
        data.theme = {};
        local themeKeys = { 'AccentColor', 'BackgroundColor', 'MainColor', 'OutlineColor', 'FontColor', 'SelectedTabColor', 'GradientColor' };
        for _, k in next, themeKeys do
            local opt = self.Library.Options[k];
            if opt and opt.Value then
                pcall(function() data.theme[k] = opt.Value:ToHex() end);
            end;
        end;
        if self.Library.Options.ThemeManager_ThemeList and self.Library.Options.ThemeManager_ThemeList.Value then
            data.theme.preset = self.Library.Options.ThemeManager_ThemeList.Value;
        end;
    end

    do
        data.widgets = {};
        local ws = getgenv().elisium_widgets;
        if type(ws) == 'table' then
            for wname, overlay in next, ws do
                if overlay and overlay.Outer then
                    local p = overlay.Outer.Position;
                    data.widgets[wname] = { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset };
                end;
            end;
        end;
    end;

    local success, encoded = pcall(httpService.JSONEncode, httpService, data);
    if not success then
        return false, 'failed to encode data';
    end;

    local okWrite = pcall(writefile, fullPath, encoded);
    if not okWrite then
        return false, 'failed to write file';
    end;
    return true;
end;

function SaveManager:Load(name)
    if not name or name == '' then
        return false, 'no config file is selected';
    end;

    local file = self.Folder .. '/settings/' .. name .. '.json';
    if not isfile(file) then
        return false, 'invalid file';
    end;

    local success, decoded = pcall(httpService.JSONDecode, httpService, readfile(file));
    if not success or type(decoded) ~= 'table' or type(decoded.objects) ~= 'table' then
        return false, 'decode error';
    end;

    for _, option in next, decoded.objects do
        if type(option) == 'table' and option.type and self.Parser[option.type] then
            task.spawn(function()
                pcall(self.Parser[option.type].Load, option.idx, option);
            end);
        end;
    end;

    if type(decoded.ui_size) == 'table' and tonumber(decoded.ui_size[1]) and self.Library.SetWindowSize then
        pcall(function() self.Library:SetWindowSize(decoded.ui_size[1], decoded.ui_size[2]) end);
    end;

    if type(decoded.theme) == 'table' then
        local TM = getgenv().ThemeManager;
        if decoded.theme.preset and TM and TM.ApplyTheme then
            pcall(function()
                TM:ApplyTheme(decoded.theme.preset);
                if self.Library.Options.ThemeManager_ThemeList then
                    self.Library.Options.ThemeManager_ThemeList:SetValue(decoded.theme.preset);
                end;
            end);
        end;
        for k, hex in next, decoded.theme do
            if k ~= 'preset' then
                local opt = self.Library.Options[k];
                if opt and opt.SetValueRGB then
                    pcall(function() opt:SetValueRGB(Color3.fromHex(hex)) end);
                end;
            end;
        end;
    end;

    if type(decoded.widgets) == 'table' then
        local ws = getgenv().elisium_widgets;
        if type(ws) == 'table' then
            for wname, pos in next, decoded.widgets do
                local overlay = ws[wname];
                if overlay and overlay.Outer and type(pos) == 'table' and #pos == 4 then
                    pcall(function() overlay.Outer.Position = UDim2.new(pos[1], pos[2], pos[3], pos[4]) end);
                end;
            end;
        end;
    end;

    return true;
end;

function SaveManager:RefreshConfigList()
    local out = {};
    local ok, list = pcall(listfiles, self.Folder .. '/settings');
    if not ok or type(list) ~= 'table' then
        return out;
    end;

    for i = 1, #list do
        local file = list[i];
        if file:sub(-5) == '.json' then
            local stripped = file:sub(1, -6);
            local name = stripped:match('([^/\\]+)$');
            if name and name ~= '' then
                out[#out + 1] = name;
            end;
        end;
    end;

    return out;
end;

function SaveManager:LoadAutoloadConfig()
    if isfile(self.Folder .. '/settings/autoload.txt') then
        local name = readfile(self.Folder .. '/settings/autoload.txt');
        if not name or name == '' then
            return
        end;

        local success, err = self:Load(name);
        if not success then
            if self.Library then
                self.Library:Notify('Failed to load autoload config: ' .. tostring(err));
            end;
            return
        end;

        if self.Library then
            self.Library:Notify(string.format('Auto loaded config %q', name));
        end;
    end;
end;

function SaveManager:BuildConfigSection(tab)
    assert(self.Library, 'Must set SaveManager.Library');

    local section = tab:AddRightGroupbox('Configuration');

    section:AddInput('SaveManager_ConfigName', { Text = 'Config name' });
    section:AddDropdown('SaveManager_ConfigList', { Text = 'Config list', Values = self:RefreshConfigList(), AllowNull = true });

    local function refreshList()
        SaveManager.Library.Options.SaveManager_ConfigList:SetValues(SaveManager:RefreshConfigList());
        SaveManager.Library.Options.SaveManager_ConfigList:SetValue(nil);
    end;

    section:AddButton('Create config', function()
        local name = SaveManager.Library.Options.SaveManager_ConfigName.Value;
        if not name or name:gsub(' ', '') == '' then
            return SaveManager.Library:Notify('Invalid config name (empty)', 2);
        end;

        local success, err = SaveManager:Save(name);
        if not success then
            return SaveManager.Library:Notify('Failed to save config: ' .. tostring(err));
        end;

        SaveManager.Library:Notify(string.format('Created config %q', name));
        refreshList();
    end);

    section:AddButton('Load config', function()
        local name = SaveManager.Library.Options.SaveManager_ConfigList.Value;
        local success, err = SaveManager:Load(name);
        if not success then
            return SaveManager.Library:Notify('Failed to load config: ' .. tostring(err));
        end;

        SaveManager.Library:Notify(string.format('Loaded config %q', name));
    end);

    section:AddButton('Overwrite config', function()
        local name = SaveManager.Library.Options.SaveManager_ConfigList.Value;
        local success, err = SaveManager:Save(name);
        if not success then
            return SaveManager.Library:Notify('Failed to overwrite config: ' .. tostring(err));
        end;

        SaveManager.Library:Notify(string.format('Overwrote config %q', name));
    end);

    section:AddButton('Delete config', function()
        local name = SaveManager.Library.Options.SaveManager_ConfigList.Value;
        if not name then
            return SaveManager.Library:Notify('No config selected', 2);
        end;

        pcall(delfile, SaveManager.Folder .. '/settings/' .. name .. '.json');
        SaveManager.Library:Notify(string.format('Deleted config %q', name));
        refreshList();
    end);

    section:AddButton('Refresh list', refreshList);

    section:AddButton('Set as autoload', function()
        local name = SaveManager.Library.Options.SaveManager_ConfigList.Value;
        if not name then
            return SaveManager.Library:Notify('No config selected', 2);
        end;

        pcall(writefile, SaveManager.Folder .. '/settings/autoload.txt', name);
        SaveManager.AutoloadLabel:SetText('Current autoload config: ' .. name);
        SaveManager.Library:Notify(string.format('Set %q to auto load', name));
    end);

    section:AddButton('Clear autoload', function()
        pcall(delfile, SaveManager.Folder .. '/settings/autoload.txt');
        SaveManager.AutoloadLabel:SetText('Current autoload config: none');
        SaveManager.Library:Notify('Cleared autoload');
    end);

    SaveManager.AutoloadLabel = section:AddLabel('Current autoload config: none', true);

    if isfile(self.Folder .. '/settings/autoload.txt') then
        local name = readfile(self.Folder .. '/settings/autoload.txt');
        if name and name ~= '' then
            SaveManager.AutoloadLabel:SetText('Current autoload config: ' .. name);
        end;
    end;

    SaveManager:SetIgnoreIndexes({ 'SaveManager_ConfigName', 'SaveManager_ConfigList' });
end;

SaveManager:BuildFolderTree();

return SaveManager;
