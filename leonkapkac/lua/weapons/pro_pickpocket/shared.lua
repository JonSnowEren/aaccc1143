-- Güvenli Bölge Durum Sabitleri (sh_safezones kodundan türetildi)
local SH_SZ_OUTSIDE = 0
local SH_SZ_ENTERING = 1
local SH_SZ_PROTECTED = 2

-- Seconds to pass until Pickpocketing is done
local PPConfig_Duration = 10

-- Seconds to wait until next Pickpocketing - Başarılı
local PPConfig_Wait = 180 

-- Seconds to wait until next Pickpocketing - Başarısız
local PPConfig_Wait_Fail = 30

-- Distance able to be stolen from
local PPConfig_Distance = 150 

-- Should stealing emit a silent sound (true or false)
local PPConfig_Sound = false 

-- Hold down to keep Pickpocketing (true or false)
local PPConfig_Hold = false 

-- YENİ: Hareket toleransı (birim cinsinden)
local PPConfig_MovementTolerance = 35 -- Hedef 2-3 adım kadar uzaklaşabilir

-- Server tarafında cooldown UI sistemi
if SERVER then
	AddCSLuaFile( "shared.lua" )
	util.AddNetworkString( "pickpocket_time_pro" )
	
	-- PRO Kapkaç cooldown UI sistemi (ayrı network stringler)
	if not _G.ProPickpocketNetworkLoaded then
		_G.ProPickpocketNetworkLoaded = true
		util.AddNetworkString("ProPickpocketCooldownStart")
		util.AddNetworkString("ProPickpocketCooldownEnd")
	end
else
	SWEP.PrintName = "PRO Kapkac" 
	SWEP.Slot = 0
	SWEP.SlotPos = 9
	SWEP.DrawAmmo = false
	SWEP.DrawCrosshair = true
end

SWEP.Base = "weapon_base"
SWEP.Author = "Leon Roleplay"
SWEP.Instructions = "Para calmak icin hedefe sol klik tıkla (%20)" -- %10'dan %20'ye güncellendi
SWEP.IconLetter = ""
SWEP.ViewModelFOV = 62
SWEP.ViewModelFlip = false
SWEP.ViewModel = Model( "models/weapons/c_crowbar.mdl" )
SWEP.WorldModel = Model( "models/weapons/w_crowbar.mdl" )
SWEP.UseHands = true
SWEP.Spawnable = true
SWEP.AdminOnly = true 
SWEP.Category = "lordtobi's Weapons"
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = 0
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = ""
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = ""

function SWEP:Initialize() 
    self:SetWeaponHoldType( "normal" )
    self.IsPickpocketing = false
end

-- Silahı tamamen gizle
function SWEP:DrawWorldModel()
    -- Hiçbir zaman world model çizme
    return
end

function SWEP:DrawViewModel()
    -- Hiçbir zaman view model çizme
    return false
end

if CLIENT then
	net.Receive( "pickpocket_time_pro", function() 
		local wep = net.ReadEntity()
        if not IsValid(wep) then return end
		wep.IsPickpocketing = true
		wep.StartPick = CurTime()
		wep.EndPick = CurTime() + PPConfig_Duration 
	end )
end

function SWEP:PrimaryAttack()
	self.Weapon:SetNextPrimaryFire( CurTime() + 0.5 ) 
	if self.IsPickpocketing then return end
	local trace = self.Owner:GetEyeTrace()
	local e = trace.Entity
	if not IsValid( e ) or not e:IsPlayer() or e == self.Owner then return end
	if trace.HitPos:Distance( self.Owner:GetShootPos() ) > PPConfig_Distance then 
		if CLIENT then self.Owner:PrintMessage( HUD_PRINTTALK, "Hedef çok uzakta." ) end
		return
	end

	if SERVER then
        local owner = self.Owner
		local attackerStatus = owner:GetNWInt("SH_SZ.Safe", SH_SZ_OUTSIDE)
		local targetStatus = e:GetNWInt("SH_SZ.Safe", SH_SZ_OUTSIDE)

        if attackerStatus == SH_SZ_ENTERING or attackerStatus == SH_SZ_PROTECTED then
            owner:ChatPrint("[PRO Kapkaç] Güvenli bölgedeyken kapkaç yapamazsın!")
            return 
        end

		if targetStatus == SH_SZ_ENTERING or targetStatus == SH_SZ_PROTECTED then
			owner:ChatPrint("[PRO Kapkaç] Hedef güvenli bölgede, kapkaç yapamazsın!")
			return 
		end

        if math.random(1, 100) <= 70 then 
            timer.Simple(0.1, function() 
                if IsValid(e) then e:ChatPrint("Ceplerin yoklanıyor, dikkat et!") end
            end)
        end
		self.IsPickpocketing = true
		self.StartPick = CurTime()
		self.EndPick = CurTime() + PPConfig_Duration 
		-- YENİ: Hedefi ve başlangıç pozisyonunu kaydet
		self.PickpocketTarget = e
		self.InitialTargetPos = e:GetPos()
		
		net.Start( "pickpocket_time_pro" ) 
		net.WriteEntity( self )
		net.Send(owner)
	end

	self:SetWeaponHoldType( "pistol" )
	
	-- Kapkaç yaparken el animasyonu
	if SERVER then
	    -- El animasyonu için gesture ekle
	    self.Owner:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_GMOD_GESTURE_POINT, true)
	end
	
	if CLIENT then
		self.Dots = self.Dots or ""
		timer.Create( "PickpocketDotsPro", 0.5, 0, function() 
			if not self:IsValid() or not self.IsPickpocketing then
				timer.Destroy( "PickpocketDotsPro" ); self.Dots = ""
				return
			end
			local len = string.len( self.Dots ); local dots = { [0] = ".", [1] = "..", [2] = "...", [3] = "" }
			self.Dots = dots[len]
		end )
	end
end

function SWEP:Holster()
    if self.IsPickpocketing then 
        self:Fail() 
    end
	self.IsPickpocketing = false
	
	if CLIENT then 
	    timer.Destroy( "PickpocketDotsPro" ) 
	    self.Dots = ""
	end
	return true
end

function SWEP:OnRemove() 
    self:Holster() 
end

function SWEP:Succeed()
    if not self.IsPickpocketing then return end
	self.IsPickpocketing = false
	self:SetWeaponHoldType( "normal" )

    -- Başarılı cooldown (180 saniye)
	self.Weapon:SetNextPrimaryFire( CurTime() + PPConfig_Wait ) 
	
    local trace = self.Owner:GetEyeTrace()
    local owner = self.Owner

    if not IsValid(trace.Entity) or not trace.Entity:IsPlayer() then 
        self:Fail()
        return 
    end
	if CLIENT then timer.Destroy( "PickpocketDotsPro" ); self.Dots = "" end

	if SERVER then
        local function FormatMoney(number)
            local s = tostring(number)
            local formatted = ""
            local len = #s
            local mod = len % 3
            if mod == 0 then mod = 3 end
            for i = 1, len do
                formatted = formatted .. string.sub(s, i, i)
                if i == mod and i ~= len then
                    formatted = formatted .. "."
                    mod = mod + 3
                end
            end
            return formatted
        end

		local target = trace.Entity
		local targetMoney = target:getDarkRPVar( "money" ) or 0
		local moneyToSteal = math.floor( targetMoney * 0.20 ) -- PRO versiyon %20
		
		if targetMoney >= moneyToSteal and moneyToSteal > 0 then
			DarkRP.payPlayer( target, owner, moneyToSteal ) 
            local formattedMoney = FormatMoney(moneyToSteal) 

            if IsValid(owner) then
                 owner:ChatPrint("[PRO Kapkaç] Başarıyla " .. formattedMoney .. " TL çaldın! (%20)")
            end
            if IsValid(target) then
                 target:ChatPrint("[PRO Kapkaç] Dikkat! " .. formattedMoney .. " TL paran çalındı! (%20)")
            end
		end

        -- Başarılı cooldown UI göster
        if IsValid(owner) then
            owner:ChatPrint("[PRO Kapkaç] Başarılı! Bekleme süresi: " .. PPConfig_Wait .. " saniye.")
            net.Start("ProPickpocketCooldownStart")
            net.WriteFloat(PPConfig_Wait)
            net.WriteString("BAŞARILI")
            net.Send(owner)
        end
	end
end

function SWEP:Fail()
    if not self.IsPickpocketing then return end
	self.IsPickpocketing = false
	self:SetWeaponHoldType( "normal" )

    -- Başarısız cooldown (30 saniye)
	self.Weapon:SetNextPrimaryFire( CurTime() + PPConfig_Wait_Fail ) 

    local owner = self.Owner
	
    if CLIENT then timer.Destroy( "PickpocketDotsPro" ); self.Dots = "" end
	
    -- İstemciye başarısızlık mesajı gönder
    if CLIENT then
        if IsValid(owner) and owner == LocalPlayer() then 
		    owner:PrintMessage( HUD_PRINTTALK, "PRO Kapkac basarisiz." )
        end
	end

    -- Başarısız cooldown UI göster
    if SERVER then
        if IsValid(owner) then
            owner:ChatPrint("[PRO Kapkaç] Başarısız! Bekleme süresi: " .. PPConfig_Wait_Fail .. " saniye.")
            net.Start("ProPickpocketCooldownStart")
            net.WriteFloat(PPConfig_Wait_Fail)
            net.WriteString("BAŞARISIZ")
            net.Send(owner)
        end
    end
end

function SWEP:Think()
	if not self.IsPickpocketing or not self.EndPick then return end
    local owner = self.Owner
    if not IsValid(owner) then self:Fail(); return end
	local trace = owner:GetEyeTrace()
	
	-- YENİ: Daha sıkı hedef kontrolü
	local target = self.PickpocketTarget or trace.Entity
	
	if not IsValid(target) or not target:IsPlayer() then 
		self:Fail()
		return 
	end
	
	-- YENİ: Başlangıç pozisyonundan ne kadar uzaklaştığını kontrol et
	if self.InitialTargetPos then
		local distanceFromStart = target:GetPos():Distance(self.InitialTargetPos)
		-- Eğer hedef başlangıç pozisyonundan toleranstan fazla uzaklaştıysa iptal et
		if distanceFromStart > PPConfig_MovementTolerance then
			self:Fail()
			return
		end
	end
	
	-- Hedefin şu anki pozisyonu ile oyuncunun pozisyonu arasındaki mesafe
	local currentDistance = target:GetPos():Distance(owner:GetPos())
	
	-- Eğer hedef oyuncudan çok uzaklaştıysa iptal et
	if currentDistance > PPConfig_Distance then 
		self:Fail()
		return 
	end
	
	-- YENİ: Oyuncunun hedefi görüyor olması gerekiyor
	-- Bakış açısı kontrolü - hedefin hala görüş alanında olması gerekiyor
	local lookDir = owner:GetAimVector()
	local targetDir = (target:GetPos() + target:OBBCenter() - owner:GetShootPos()):GetNormalized()
	local dotProduct = lookDir:Dot(targetDir)
	
	-- Eğer hedef görüş açısının dışındaysa (0.5 = ~60 derece)
	if dotProduct < 0.5 then 
		self:Fail()
		return 
	end
	
	if PPConfig_Hold and not owner:KeyDown( IN_ATTACK ) then self:Fail(); return end
	if self.EndPick <= CurTime() then self:Succeed(); return end
end

function SWEP:DrawHUD()
	if self.IsPickpocketing and self.EndPick and IsValid(self.Owner) and self.Owner == LocalPlayer() then
		self.Dots = self.Dots or ""
		local w = ScrW(); local h = ScrH(); local x, y, width, height = w / 2 - w / 10, h / 2 - 60, w / 5, h / 15
		draw.RoundedBox( 8, x, y, width, height, Color( 10, 10, 10, 120 ) )
		local time = self.EndPick - self.StartPick; if time <= 0 then time = 0.01 end
		local curtime = CurTime() - self.StartPick; if curtime < 0 then curtime = 0 end
		local status = math.Clamp( curtime / time, 0, 1); local BarWidth = status * ( width - 16 )
        if BarWidth < 0 then BarWidth = 0 end; local cornerRadius = math.Min( 8, BarWidth / 3 * 2 - BarWidth / 3 * 2 % 2 )
        if cornerRadius < 0 then cornerRadius = 0 end
		draw.RoundedBox( cornerRadius, x + 8, y + 8, BarWidth, height - 16, Color( 255 - ( status * 255 ), 0 + ( status * 255 ), 0, 255 ) )
		draw.DrawNonParsedSimpleText( "PRO Caliniyor" .. self.Dots, "Trebuchet24", w / 2, y + height / 2, Color( 255, 255, 255, 255 ), 1, 1 )
	end
end

function SWEP:SecondaryAttack() end

-- Client tarafında modern cooldown paneli
if CLIENT then
    local proPickpocketCooldownEndTime = 0
    local isShowingProPickpocketCooldown = false
    local proCooldownStatus = ""
    
    -- Network mesajlarını al
    if not _G.ProPickpocketNetworkClientLoaded then
        _G.ProPickpocketNetworkClientLoaded = true
        
        net.Receive("ProPickpocketCooldownStart", function()
            local cooldownTime = net.ReadFloat()
            local status = net.ReadString()
            proPickpocketCooldownEndTime = CurTime() + cooldownTime
            isShowingProPickpocketCooldown = true
            proCooldownStatus = status
        end)
        
        net.Receive("ProPickpocketCooldownEnd", function()
            isShowingProPickpocketCooldown = false
            chat.AddText(Color(255, 165, 0), "[PRO Kapkaç] ", Color(255, 255, 255), "Cooldown bitti, tekrar kapkaç yapabilirsin!")
        end)
    end
    
    -- Modern ve güzel panel çizimi - PRO versiyonu (turuncu tema)
    local function DrawProPickpocketCooldownPanel()
        if not isShowingProPickpocketCooldown then return end
        
        local currentTime = CurTime()
        local remainingTime = proPickpocketCooldownEndTime - currentTime
        
        if remainingTime <= 0 then
            isShowingProPickpocketCooldown = false
            -- Cooldown bittiğinde bilgi mesajı
            chat.AddText(Color(255, 165, 0), "[PRO Kapkaç] ", Color(255, 255, 255), "Cooldown bitti!")
            return
        end
        
        local scrW, scrH = ScrW(), ScrH()
        
        -- Panel boyutları - daha büyük ve modern
        local panelW = 380 -- PRO versiyon biraz daha büyük
        local panelH = 85
        local panelX = (scrW - panelW) / 2
        local panelY = 280 -- Normal kapkaç panelinin altında
        
        -- Arka plan gradient efekti - PRO için daha parlak
        local alpha = math.sin(CurTime() * 2.5) * 15 + 250 -- Daha belirgin yanıp sönme
        draw.RoundedBox(12, panelX - 3, panelY - 3, panelW + 6, panelH + 6, Color(255, 165, 0, 50)) -- Turuncu border
        draw.RoundedBox(10, panelX, panelY, panelW, panelH, Color(30, 20, 5, alpha)) -- Koyu turuncu arka plan
        
        -- Duruma göre renk belirleme - PRO tema
        local accentColor = Color(255, 200, 0, 255) -- Altın sarısı (başarılı)
        local iconText = "★" -- PRO için yıldız ikonu
        if proCooldownStatus == "BAŞARISIZ" then
            accentColor = Color(255, 100, 50, 255) -- Turuncu-kırmızı (başarısız)
            iconText = "✗"
        end
        
        -- Üst çizgi (accent) - Kalın ve PRO
        draw.RoundedBox(10, panelX, panelY, panelW, 8, accentColor)
        
        -- Sol tarafta PRO ikon
        draw.SimpleText(iconText, "DermaLarge", panelX + 30, panelY + 30, accentColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        
        -- Zaman hesaplama
        local minutes = math.floor(remainingTime / 60)
        local seconds = math.floor(remainingTime % 60)
        local timeText = string.format("%02d:%02d", minutes, seconds)
        
        -- Başlık - PRO versiyonu
        local titleText = "PRO KAPKAÇ BEKLEME SURESI - " .. proCooldownStatus
        draw.SimpleText(titleText, "DermaDefaultBold", panelX + 70, panelY + 22, Color(255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        
        -- Zaman gösterimi - Sağ tarafta
        draw.SimpleText(timeText, "DermaLarge", panelX + panelW - 40, panelY + 30, accentColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        
        -- Progress bar - Alt kısımda
        local progressW = panelW - 50
        local progressH = 8
        local progressX = panelX + 25
        local progressY = panelY + panelH - 18
        
        -- Progress bar arka plan
        draw.RoundedBox(4, progressX, progressY, progressW, progressH, Color(60, 40, 0, 255))
        
        -- Progress bar dolgu
        local totalCooldown = (proCooldownStatus == "BAŞARISIZ") and PPConfig_Wait_Fail or PPConfig_Wait
        local progress = 1 - (remainingTime / totalCooldown)
        local fillW = progressW * progress
        
        -- Gradient progress bar - PRO versiyonu
        for i = 0, fillW, 3 do
            local alpha = math.min(255, (i / fillW) * 255)
            local color = Color(accentColor.r, accentColor.g, accentColor.b, alpha)
            draw.RoundedBox(4, progressX + i, progressY, 3, progressH, color)
        end
        
        -- Progress yüzdesi ve PRO badge
        local percentText = string.format("%.1f%% • PRO", progress * 100)
        draw.SimpleText(percentText, "DermaDefault", panelX + panelW/2, panelY + 55, Color(255, 200, 100), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    
    -- Panel çizimini hook'la
    if not _G.ProPickpocketHUDLoaded then
        _G.ProPickpocketHUDLoaded = true
        hook.Add("HUDPaint", "DrawProPickpocketCooldownPanelModern", DrawProPickpocketCooldownPanel)
    end
    
    -- Başlangıç mesajı
    if not _G.ProPickpocketInitLoaded then
        _G.ProPickpocketInitLoaded = true
        hook.Add("Initialize", "ProPickpocketSystemInit", function()
            timer.Simple(2.5, function()
                chat.AddText(Color(255, 165, 0), "[PRO Kapkaç Sistemi] ", Color(255, 255, 255), "Modern cooldown sistemi yüklendi!")
            end)
        end)
    end
end