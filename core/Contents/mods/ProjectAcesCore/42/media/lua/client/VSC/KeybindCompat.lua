require "VSC/Settings"
require "OptionScreens/MainOptions"
VSC.KeybindCompat=VSC.KeybindCompat or {}
local C=VSC.KeybindCompat
function C.install()
    if MainOptions.onKeyBindingBtnPress==C.wrapper then return end
    local original=MainOptions.onKeyBindingBtnPress
    C.wrapper=function(self,button,...)
        local row
        for _,option in ipairs(VSC.Settings.options.data) do
            local element=option.type=="keybind" and option.element
            if element and element.btn==button then row=element;break end
        end
        -- Keep the original translation key while vanilla builds the dialog's label.
        original(self,button,...)
        local dialog=MainOptions.setKeybindDialog
        if row and dialog and dialog.isModBind and dialog.keybindName==button.internal then
            -- B42 stores translated label names in keyText, but passes raw option
            -- names to ISSetKeybindDialog. All native assignment/clear/default and
            -- duplicate actions subsequently look up keyText by dialog.keybindName.
            dialog.keybindName=row.txt:getName()
        end
    end
    MainOptions.onKeyBindingBtnPress=C.wrapper
end
C.install()
