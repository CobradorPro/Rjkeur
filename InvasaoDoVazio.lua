--[[
================================================================================
	INVASÃO DO VAZIO  ("Void Invasion")
	Habilidade cinematográfica de qualidade AAA — LocalScript ÚNICO
--------------------------------------------------------------------------------
	INSTALAÇÃO
		1. Roblox Studio -> StarterPlayer -> StarterPlayerScripts
		2. Insira um LocalScript e cole TODO este código.
		3. Rode o jogo e pressione [Q] (PC) ou toque no botão "INVASÃO DO VAZIO"
		   (mobile / tablet).

	CARACTERÍSTICAS
		* Nenhum ModuleScript, nenhum plugin, nenhum asset externo obrigatório.
		* 100% client-side (puramente visual) — não afeta outros jogadores.
		* Compatível com PC, Console e Mobile.
		* Todos os objetos vivem dentro de UMA pasta descartável e todas as
		  conexões são registadas e limpas ao final (ver secção 02 - Registry).

	ESTRUTURA DO ARQUIVO
		00 . Serviços e referências
		01 . Configuração central (ajuste tudo por aqui)
		02 . Utilitários (Registry, math helpers, curvas de animação)
		03 . Estado global, fábrica de partes e loop mestre
		04 . Interface (botão mobile, vinheta, glitch, aberração cromática)
		05 . Pós-processamento e iluminação
		06 . Áudio (fade-out do ambiente + sons do vazio)
		07 . Câmera (shake procedural, FOV dinâmico)
		08 . FASE 1 — Início
		09 . FASE 2 — Corrupção
		10 . FASE 3 — Manifestação
		11 . FASE 4 — Ataque
		12 . FASE 5 — Encerramento
		13 . Orquestração da sequência e limpeza
		14 . Entrada do jogador (teclado + toque)
================================================================================
]]

--==============================================================================
-- 00 . SERVIÇOS E REFERÊNCIAS
--==============================================================================

local Players          = game:GetService("Players")
local TweenService     = game:GetService("TweenService")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local SoundService     = game:GetService("SoundService")
local Workspace        = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")
local Camera      = Workspace.CurrentCamera

--==============================================================================
-- 01 . CONFIGURAÇÃO CENTRAL
--      Todo o "tuning" da habilidade concentrado num só lugar.
--==============================================================================

local CONFIG = {
	--------------------------------------------------------------------------
	-- Controlos
	--------------------------------------------------------------------------
	Tecla    = Enum.KeyCode.Q,   -- tecla de ativação no PC
	Cooldown = 8,                -- segundos de espera após terminar

	--------------------------------------------------------------------------
	-- Duração de cada fase (segundos)
	--------------------------------------------------------------------------
	Duracao = {
		Inicio       = 3.2,
		Corrupcao    = 5.5,
		Manifestacao = 5.5,
		Ataque       = 7.5,
		Encerramento = 5.0,
	},

	--------------------------------------------------------------------------
	-- Geometria da arena de efeitos
	--------------------------------------------------------------------------
	Raio       = 95,    -- raio de ação em studs à volta do jogador
	AlturaOlho = 780,   -- altura do olho cósmico
	RaioOlho   = 175,   -- raio da esfera do olho

	--------------------------------------------------------------------------
	-- Quantidades (reduza estes números em dispositivos mais fracos)
	--------------------------------------------------------------------------
	Rachaduras      = 22,
	Cubos           = 30,
	Fragmentos      = 16,
	EsferasOrbitais = 7,
	Portais         = 6,
	Tentaculos      = 6,
	SegmentosTentac = 14,
	FeixesPorOnda   = 4,
	IntervaloOnda   = 0.5,
	RaiosCeu        = 1.1,   -- intervalo médio entre relâmpagos escuros

	--------------------------------------------------------------------------
	-- Paleta cromática do Vazio
	--------------------------------------------------------------------------
	Cor = {
		Vazio   = Color3.fromRGB(  6,   4,  10),  -- preto arroxeado
		Escuro  = Color3.fromRGB( 16,  10,  26),
		Roxo    = Color3.fromRGB(110,  30, 190),
		Violeta = Color3.fromRGB(168,  85, 247),
		Brilho  = Color3.fromRGB(216, 160, 255),
		Frio    = Color3.fromRGB( 90, 120, 190),
	},

	--------------------------------------------------------------------------
	-- Símbolos "desconhecidos" (glifos rúnicos / arcanos)
	--------------------------------------------------------------------------
	Glifos = {
		"ᚨ","ᛉ","ᛟ","ᚦ","ᛞ","ᛝ","ᚱ","ᛃ","ᛒ","ᛗ",
		"Ѫ","Ѧ","Ϟ","Ѯ","Ѱ","⌬","⍟","⏃","⏁","⌖",
	},

	--------------------------------------------------------------------------
	-- Texturas nativas do Roblox (sempre disponíveis, sem upload)
	--------------------------------------------------------------------------
	Textura = {
		Fumaca   = "rbxasset://textures/particles/smoke_main.dds",
		Faisca   = "rbxasset://textures/particles/sparkles_main.dds",
		Explosao = "rbxasset://textures/particles/explosion01_implosion_main.dds",
	},
}

--==============================================================================
-- 02 . UTILITÁRIOS
--==============================================================================

--------------------------------------------------------------------------------
-- 02.1 . Registry — coletor universal de "lixo".
--        Guarda conexões, tweens, instâncias e funções de restauração, e
--        desfaz tudo de uma só vez em :Limpar(). É o nosso seguro contra
--        vazamentos de memória e efeitos presos.
--------------------------------------------------------------------------------
local Registry = {}
Registry.__index = Registry

function Registry.novo()
	return setmetatable({ itens = {} }, Registry)
end

function Registry:Add(item)
	table.insert(self.itens, item)
	return item
end

function Registry:Limpar()
	-- percorre ao contrário: os últimos registados são desfeitos primeiro
	for i = #self.itens, 1, -1 do
		local item = self.itens[i]
		self.itens[i] = nil

		local ok = pcall(function()
			if typeof(item) == "RBXScriptConnection" then
				item:Disconnect()
			elseif typeof(item) == "function" then
				item()                         -- função de restauração
			elseif typeof(item) == "Instance" then
				if item:IsA("TweenBase") then
					item:Cancel()
				end
				item:Destroy()
			end
		end)

		if not ok then
			warn("[InvasaoDoVazio] falha ao limpar um item do registry")
		end
	end
end

--------------------------------------------------------------------------------
-- 02.2 . Math helpers
--------------------------------------------------------------------------------
local rng = Random.new()

local function aleatorio(min, max)            -- número real aleatório
	return rng:NextNumber(min, max)
end

local function inteiro(min, max)              -- inteiro aleatório
	return rng:NextInteger(min, max)
end

local function escolher(lista)                -- item aleatório de uma lista
	return lista[rng:NextInteger(1, #lista)]
end

local function lerp(a, b, t)                  -- interpolação linear
	return a + (b - a) * t
end

local function clamp(v, min, max)
	if v < min then return min end
	if v > max then return max end
	return v
end

-- Ponto aleatório num disco horizontal (espalha efeitos pelo chão)
local function pontoNoDisco(centro, raioMin, raioMax)
	local ang  = aleatorio(0, math.pi * 2)
	local dist = math.sqrt(aleatorio(0, 1)) * (raioMax - raioMin) + raioMin
	return centro + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
end

--------------------------------------------------------------------------------
-- 02.3 . Curvas de animação reutilizáveis
--------------------------------------------------------------------------------
local EASE = {
	Suave    = function(t) return TweenInfo.new(t, Enum.EasingStyle.Quad,        Enum.EasingDirection.InOut) end,
	Saida    = function(t) return TweenInfo.new(t, Enum.EasingStyle.Quint,       Enum.EasingDirection.Out)   end,
	Entrada  = function(t) return TweenInfo.new(t, Enum.EasingStyle.Quint,       Enum.EasingDirection.In)    end,
	Elastico = function(t) return TweenInfo.new(t, Enum.EasingStyle.Back,        Enum.EasingDirection.Out)   end,
	Explosao = function(t) return TweenInfo.new(t, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)   end,
	Linear   = function(t) return TweenInfo.new(t, Enum.EasingStyle.Linear,      Enum.EasingDirection.InOut) end,
	Sine     = function(t) return TweenInfo.new(t, Enum.EasingStyle.Sine,        Enum.EasingDirection.InOut) end,
}

--==============================================================================
-- 03 . ESTADO GLOBAL, FÁBRICA DE PARTES E LOOP MESTRE
--==============================================================================

local Estado = {
	ativo       = false,          -- sequência a decorrer?
	emCooldown  = false,
	relogio     = 0,              -- tempo acumulado desde o início
	intensidade = 0,              -- 0..1 — "quanto o Vazio já tomou conta"
	shake       = 0,              -- amplitude atual do camera shake
	registry    = nil,            -- Registry da execução corrente
	pasta       = nil,            -- Folder no Workspace com todos os objetos 3D
	raiz        = nil,            -- HumanoidRootPart do jogador
	chaoY       = 0,              -- altura do solo detectada
	centro      = Vector3.new(),  -- centro da arena
}

-- Conjunto de funções chamadas todo o frame. Manter UM único RenderStepped
-- global (em vez de um por efeito) é a maior otimização deste script.
local Updaters = {}

local function addUpdater(fn)
	Updaters[fn] = true
	return fn
end

local function removeUpdater(fn)
	Updaters[fn] = nil
end

--------------------------------------------------------------------------------
-- 03.1 . Pasta única de efeitos no Workspace
--------------------------------------------------------------------------------
local function criarPasta()
	local pasta = Instance.new("Folder")
	pasta.Name   = "FX_InvasaoDoVazio"
	pasta.Parent = Workspace
	return pasta
end

--------------------------------------------------------------------------------
-- 03.2 . Fábrica de partes — nascem já otimizadas: ancoradas, sem colisão,
--        sem query, sem toque e sem projeção de sombra.
--------------------------------------------------------------------------------
local function novaParte(props)
	local p = Instance.new("Part")
	p.Anchored      = true
	p.CanCollide    = false
	p.CanQuery      = false
	p.CanTouch      = false
	p.CastShadow    = false
	p.Locked        = true
	p.TopSurface    = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material      = Enum.Material.Neon
	p.Color         = CONFIG.Cor.Roxo

	for chave, valor in pairs(props or {}) do
		p[chave] = valor
	end

	if not p.Parent then
		p.Parent = Estado.pasta
	end
	return p
end

--------------------------------------------------------------------------------
-- 03.3 . Tween helper — cria, toca e (opcionalmente) regista o tween.
--------------------------------------------------------------------------------
local function animar(objeto, info, alvo, registar)
	local tw = TweenService:Create(objeto, info, alvo)
	if registar and Estado.registry then
		Estado.registry:Add(tw)
	end
	tw:Play()
	return tw
end

--------------------------------------------------------------------------------
-- 03.4 . "Driver numérico": NumberValue tweenado que serve de fonte de
--        progresso (0->1) para animações procedurais complexas (olho, mãos,
--        tentáculos), impossíveis de exprimir com um Tween direto.
--------------------------------------------------------------------------------
local function driver(de, para, info)
	local nv = Instance.new("NumberValue")
	nv.Value  = de
	nv.Parent = Estado.pasta
	animar(nv, info, { Value = para })
	return nv
end

--------------------------------------------------------------------------------
-- 03.5 . Destruição atrasada e segura (substituto leve do Debris)
--------------------------------------------------------------------------------
local function destruirApos(objeto, tempo)
	task.delay(tempo, function()
		if objeto and objeto.Parent then
			objeto:Destroy()
		end
	end)
	return objeto
end

--------------------------------------------------------------------------------
-- 03.6 . Raycast para encontrar o solo (ignora o personagem e a pasta de FX)
--------------------------------------------------------------------------------
local function alturaDoSolo(posicao)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character, Estado.pasta }
	params.IgnoreWater = true

	local resultado = Workspace:Raycast(posicao + Vector3.new(0, 60, 0), Vector3.new(0, -600, 0), params)
	if resultado then
		return resultado.Position.Y
	end
	return posicao.Y - 3   -- fallback: um pouco abaixo dos pés
end

--==============================================================================
-- 04 . INTERFACE (2D)
--      Vinheta, glitches, aberração cromática simulada e botão mobile.
--==============================================================================

local UI = {}          -- elementos criados por execução
local BotaoGui = nil   -- ScreenGui permanente do botão (criado uma só vez)

--------------------------------------------------------------------------------
-- 04.1 . Camada de efeitos de tela
--------------------------------------------------------------------------------
local function criarCamadaDeTela()
	local gui = Instance.new("ScreenGui")
	gui.Name           = "VoidOverlay"
	gui.ResetOnSpawn   = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder   = 500
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	gui.Parent         = PlayerGui
	Estado.registry:Add(gui)

	------------------------------------------------------------------
	-- Escurecimento global (o "sangramento" do vazio sobre a tela)
	------------------------------------------------------------------
	local escuro = Instance.new("Frame")
	escuro.Name                   = "Escurecimento"
	escuro.Size                   = UDim2.fromScale(1, 1)
	escuro.BackgroundColor3       = CONFIG.Cor.Vazio
	escuro.BackgroundTransparency = 1
	escuro.BorderSizePixel        = 0
	escuro.ZIndex                 = 1
	escuro.Parent                 = gui

	------------------------------------------------------------------
	-- Vinheta escura nas bordas (gradiente radial simulado com 4 faixas)
	------------------------------------------------------------------
	local vinheta = Instance.new("Frame")
	vinheta.Name                   = "Vinheta"
	vinheta.Size                   = UDim2.fromScale(1, 1)
	vinheta.BackgroundTransparency = 1
	vinheta.BorderSizePixel        = 0
	vinheta.ZIndex                 = 2
	vinheta.Parent                 = gui

	local lados = {
		{ UDim2.fromScale(1, 0.34), UDim2.fromScale(0, 0), Vector2.new(0, 0), 270 },  -- topo
		{ UDim2.fromScale(1, 0.34), UDim2.fromScale(0, 1), Vector2.new(0, 1),  90 },  -- base
		{ UDim2.fromScale(0.28, 1), UDim2.fromScale(0, 0), Vector2.new(0, 0), 180 },  -- esquerda
		{ UDim2.fromScale(0.28, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0),   0 },  -- direita
	}
	local faixasVinheta = {}
	for _, dados in ipairs(lados) do
		local f = Instance.new("Frame")
		f.Size                   = dados[1]
		f.Position               = dados[2]
		f.AnchorPoint            = dados[3]
		f.BackgroundColor3       = CONFIG.Cor.Vazio
		f.BackgroundTransparency = 1
		f.BorderSizePixel        = 0
		f.ZIndex                 = 2
		f.Parent                 = vinheta

		local grad = Instance.new("UIGradient")
		grad.Rotation = dados[4]
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		grad.Parent = f
		table.insert(faixasVinheta, f)
	end

	------------------------------------------------------------------
	-- Aberração cromática simulada: duas camadas (vermelha e ciano)
	-- ligeiramente deslocadas, visíveis apenas nas bordas graças ao
	-- gradiente de transparência.
	------------------------------------------------------------------
	local function camadaCromatica(cor, zindex)
		local f = Instance.new("Frame")
		f.Size                   = UDim2.fromScale(1.03, 1.03)
		f.Position               = UDim2.fromScale(0.5, 0.5)
		f.AnchorPoint            = Vector2.new(0.5, 0.5)
		f.BackgroundColor3       = cor
		f.BackgroundTransparency = 1
		f.BorderSizePixel        = 0
		f.ZIndex                 = zindex
		f.Parent                 = gui

		local grad = Instance.new("UIGradient")
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.00, 0.15),
			NumberSequenceKeypoint.new(0.45, 1.00),
			NumberSequenceKeypoint.new(0.55, 1.00),
			NumberSequenceKeypoint.new(1.00, 0.15),
		})
		grad.Parent = f
		return f
	end

	local cromRed  = camadaCromatica(Color3.fromRGB(255, 40, 60),  3)
	local cromCyan = camadaCromatica(Color3.fromRGB(40, 200, 255), 3)

	------------------------------------------------------------------
	-- Contentor dos glitches
	------------------------------------------------------------------
	local glitchBox = Instance.new("Frame")
	glitchBox.Name                   = "Glitches"
	glitchBox.Size                   = UDim2.fromScale(1, 1)
	glitchBox.BackgroundTransparency = 1
	glitchBox.ClipsDescendants       = true
	glitchBox.ZIndex                 = 6
	glitchBox.Parent                 = gui

	------------------------------------------------------------------
	-- Flash usado nos impactos
	------------------------------------------------------------------
	local flash = Instance.new("Frame")
	flash.Name                   = "Flash"
	flash.Size                   = UDim2.fromScale(1, 1)
	flash.BackgroundColor3       = CONFIG.Cor.Brilho
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel        = 0
	flash.ZIndex                 = 8
	flash.Parent                 = gui

	------------------------------------------------------------------
	-- Título cinematográfico (aparece na manifestação)
	------------------------------------------------------------------
	local titulo = Instance.new("TextLabel")
	titulo.Name                   = "Titulo"
	titulo.Size                   = UDim2.fromScale(0.8, 0.14)
	titulo.Position               = UDim2.fromScale(0.5, 0.28)
	titulo.AnchorPoint            = Vector2.new(0.5, 0.5)
	titulo.BackgroundTransparency = 1
	titulo.Font                   = Enum.Font.GothamBlack
	titulo.Text                   = "INVASÃO DO VAZIO"
	titulo.TextColor3             = CONFIG.Cor.Brilho
	titulo.TextScaled             = true
	titulo.TextTransparency       = 1
	titulo.TextStrokeColor3       = CONFIG.Cor.Vazio
	titulo.TextStrokeTransparency = 1
	titulo.ZIndex                 = 7
	titulo.Parent                 = gui

	UI = {
		gui       = gui,
		escuro    = escuro,
		vinheta   = faixasVinheta,
		cromRed   = cromRed,
		cromCyan  = cromCyan,
		glitchBox = glitchBox,
		flash     = flash,
		titulo    = titulo,
	}
	return UI
end

--------------------------------------------------------------------------------
-- 04.2 . Pulso de glitch: retângulos coloridos que piscam por instantes
--------------------------------------------------------------------------------
local function pulsoDeGlitch(quantidade, duracao)
	if not UI.glitchBox then return end
	quantidade = quantidade or 6
	duracao    = duracao or 0.12

	for _ = 1, quantidade do
		local barra = Instance.new("Frame")
		barra.Size                   = UDim2.new(aleatorio(0.15, 1.0), 0, 0, inteiro(2, 26))
		barra.Position               = UDim2.new(aleatorio(-0.1, 0.6), 0, aleatorio(0, 1), 0)
		barra.BackgroundColor3       = escolher({
			CONFIG.Cor.Violeta, CONFIG.Cor.Brilho,
			Color3.fromRGB(255, 60, 90), Color3.fromRGB(60, 230, 255), CONFIG.Cor.Vazio,
		})
		barra.BackgroundTransparency = aleatorio(0.1, 0.5)
		barra.BorderSizePixel        = 0
		barra.ZIndex                 = 6
		barra.Parent                 = UI.glitchBox

		-- desliza lateralmente enquanto desaparece
		animar(barra, EASE.Linear(duracao), {
			Position               = barra.Position + UDim2.new(aleatorio(-0.25, 0.25), 0, 0, 0),
			BackgroundTransparency = 1,
		})
		destruirApos(barra, duracao + 0.1)
	end
end

--------------------------------------------------------------------------------
-- 04.3 . Flash de tela
--------------------------------------------------------------------------------
local function flashDeTela(cor, forca, tempo)
	if not UI.flash then return end
	UI.flash.BackgroundColor3       = cor or CONFIG.Cor.Brilho
	UI.flash.BackgroundTransparency = 1 - (forca or 0.35)
	animar(UI.flash, EASE.Saida(tempo or 0.5), { BackgroundTransparency = 1 })
end

--------------------------------------------------------------------------------
-- 04.4 . Aberração cromática animada (deslocamento por frame)
--------------------------------------------------------------------------------
local function iniciarAberracaoCromatica()
	local fn = addUpdater(function()
		if not (UI.cromRed and UI.cromRed.Parent) then return end

		-- amplitude cresce com a intensidade do Vazio + ruído do shake
		local amp   = 2 + Estado.intensidade * 12 + Estado.shake * 3
		local ondaX = math.sin(Estado.relogio * 3.1) * amp
		local ondaY = math.cos(Estado.relogio * 2.3) * amp * 0.4

		UI.cromRed.Position  = UDim2.new(0.5,  ondaX, 0.5,  ondaY)
		UI.cromCyan.Position = UDim2.new(0.5, -ondaX, 0.5, -ondaY)

		local vis = clamp(Estado.intensidade, 0, 1)
		UI.cromRed.BackgroundTransparency  = lerp(1, 0.82, vis)
		UI.cromCyan.BackgroundTransparency = lerp(1, 0.82, vis)
	end)
	Estado.registry:Add(function() removeUpdater(fn) end)
end

--------------------------------------------------------------------------------
-- 04.5 . Botão mobile (permanente, criado uma única vez)
--------------------------------------------------------------------------------
local function criarBotaoMobile(aoAtivar)
	-- Só criamos o botão em dispositivos com toque.
	if not UserInputService.TouchEnabled then return end

	local gui = Instance.new("ScreenGui")
	gui.Name         = "VoidAbilityButton"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 400
	gui.Parent       = PlayerGui

	local botao = Instance.new("TextButton")
	botao.Name             = "BotaoVazio"
	botao.AnchorPoint      = Vector2.new(1, 1)
	botao.Position         = UDim2.new(1, -22, 1, -110)
	botao.Size             = UDim2.new(0, 132, 0, 132)
	botao.BackgroundColor3 = CONFIG.Cor.Escuro
	botao.AutoButtonColor  = false
	botao.Text             = "INVASÃO\nDO VAZIO"
	botao.Font             = Enum.Font.GothamBold
	botao.TextSize         = 17
	botao.TextColor3       = CONFIG.Cor.Brilho
	botao.Parent           = gui

	local canto = Instance.new("UICorner")
	canto.CornerRadius = UDim.new(1, 0)
	canto.Parent = botao

	local borda = Instance.new("UIStroke")
	borda.Color        = CONFIG.Cor.Violeta
	borda.Thickness    = 2.5
	borda.Transparency = 0.15
	borda.Parent       = botao

	local grad = Instance.new("UIGradient")
	grad.Color    = ColorSequence.new(CONFIG.Cor.Roxo, CONFIG.Cor.Vazio)
	grad.Rotation = 90
	grad.Parent   = botao

	-- Pulsação idle do botão (contínua e barata)
	task.spawn(function()
		while gui.Parent do
			TweenService:Create(borda, EASE.Suave(1.1), { Thickness = 4.5, Transparency = 0.05 }):Play()
			task.wait(1.1)
			TweenService:Create(borda, EASE.Suave(1.1), { Thickness = 2.0, Transparency = 0.35 }):Play()
			task.wait(1.1)
		end
	end)

	botao.Activated:Connect(function()
		-- feedback tátil visual
		TweenService:Create(botao, EASE.Elastico(0.25), { Size = UDim2.new(0, 118, 0, 118) }):Play()
		task.delay(0.25, function()
			TweenService:Create(botao, EASE.Elastico(0.25), { Size = UDim2.new(0, 132, 0, 132) }):Play()
		end)
		aoAtivar()
	end)

	BotaoGui = gui
	return gui
end

--==============================================================================
-- 05 . PÓS-PROCESSAMENTO E ILUMINAÇÃO
--==============================================================================

local Post = {}   -- referências dos efeitos criados

--------------------------------------------------------------------------------
-- 05.1 . Guarda o estado original da Lighting e devolve uma restauração
--------------------------------------------------------------------------------
local function salvarLighting()
	local original = {
		Ambient                  = Lighting.Ambient,
		OutdoorAmbient           = Lighting.OutdoorAmbient,
		Brightness               = Lighting.Brightness,
		ColorShift_Top           = Lighting.ColorShift_Top,
		ColorShift_Bottom        = Lighting.ColorShift_Bottom,
		FogColor                 = Lighting.FogColor,
		FogStart                 = Lighting.FogStart,
		FogEnd                   = Lighting.FogEnd,
		ExposureCompensation     = Lighting.ExposureCompensation,
		EnvironmentDiffuseScale  = Lighting.EnvironmentDiffuseScale,
		EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
	}

	-- Atmosphere: pode ou não existir no jogo do utilizador
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	local atmOriginal, atmCriada = nil, false
	if atm then
		atmOriginal = {
			Density = atm.Density, Offset = atm.Offset, Color = atm.Color,
			Decay   = atm.Decay,   Glare  = atm.Glare,  Haze  = atm.Haze,
		}
	else
		atm = Instance.new("Atmosphere")
		atm.Density = 0.3
		atm.Parent  = Lighting
		atmCriada   = true
	end

	local restaurar = function()
		for chave, valor in pairs(original) do
			pcall(function() Lighting[chave] = valor end)
		end
		if atmCriada then
			if atm and atm.Parent then atm:Destroy() end
		elseif atmOriginal then
			for chave, valor in pairs(atmOriginal) do
				pcall(function() atm[chave] = valor end)
			end
		end
	end

	return atm, restaurar
end

--------------------------------------------------------------------------------
-- 05.2 . Cria os efeitos de pós-processamento (todos começam neutros)
--------------------------------------------------------------------------------
local function criarPosProcessamento()
	local atm, restaurarLighting = salvarLighting()
	Estado.registry:Add(restaurarLighting)

	-- Bloom escuro: threshold alto faz com que só o neon roxo "sangre",
	-- criando o característico brilho sombrio.
	local bloom = Instance.new("BloomEffect")
	bloom.Name      = "Void_Bloom"
	bloom.Intensity = 0
	bloom.Size      = 56
	bloom.Threshold = 1.05
	bloom.Parent    = Lighting
	Estado.registry:Add(bloom)

	-- ColorCorrection fria e dessaturada
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name       = "Void_CC"
	cc.Saturation = 0
	cc.Contrast   = 0
	cc.Brightness = 0
	cc.TintColor  = Color3.new(1, 1, 1)
	cc.Parent     = Lighting
	Estado.registry:Add(cc)

	-- Blur animado
	local blur = Instance.new("BlurEffect")
	blur.Name   = "Void_Blur"
	blur.Size   = 0
	blur.Parent = Lighting
	Estado.registry:Add(blur)

	-- Raios de luz sujos no céu
	local sun = Instance.new("SunRaysEffect")
	sun.Name      = "Void_SunRays"
	sun.Intensity = 0
	sun.Spread    = 1
	sun.Parent    = Lighting
	Estado.registry:Add(sun)

	-- Depth of Field: foco cinematográfico no jogador
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name          = "Void_DOF"
	dof.FarIntensity  = 0
	dof.NearIntensity = 0
	dof.FocusDistance = 30
	dof.InFocusRadius = 100
	dof.Parent        = Lighting
	Estado.registry:Add(dof)

	Post = { bloom = bloom, cc = cc, blur = blur, sun = sun, dof = dof, atm = atm }
	return Post
end

--------------------------------------------------------------------------------
-- 05.3 . Iluminação pulsando lentamente + piscar elétrico
--------------------------------------------------------------------------------
local function iniciarPulsoDeIluminacao()
	local brilhoBase = Lighting.Brightness

	local fn = addUpdater(function()
		local i = Estado.intensidade

		-- Onda lenta (a "respiração" do Vazio)
		local respiracao = math.sin(Estado.relogio * 0.85) * 0.5 + 0.5

		-- Ruído rápido de curto-circuito
		local flicker = 1
		if rng:NextNumber() < 0.06 * i then
			flicker = aleatorio(0.15, 0.55)
		end

		Lighting.Brightness = lerp(brilhoBase, brilhoBase * (0.18 + respiracao * 0.35), i) * flicker

		-- Bloom respira junto
		if Post.bloom and Post.bloom.Parent then
			Post.bloom.Intensity = lerp(0, 1.15 + respiracao * 0.9, i)
		end

		-- Exposição negativa: o mundo "afunda"
		Lighting.ExposureCompensation = lerp(0, -0.55, i)
	end)

	Estado.registry:Add(function() removeUpdater(fn) end)
end

--==============================================================================
-- 06 . ÁUDIO
--==============================================================================

--------------------------------------------------------------------------------
-- 06.1 . Silenciar gradualmente TODO o som do ambiente e restaurar no fim
--------------------------------------------------------------------------------
local function silenciarAmbiente(tempo)
	local capturados = {}

	local function capturar(container)
		for _, item in ipairs(container:GetDescendants()) do
			if item:IsA("Sound") and item.Volume > 0 and not item:IsDescendantOf(Estado.pasta) then
				table.insert(capturados, { som = item, volume = item.Volume })
			end
		end
	end

	capturar(Workspace)
	capturar(SoundService)

	-- Fade-out suave
	for _, dados in ipairs(capturados) do
		animar(dados.som, EASE.Suave(tempo), { Volume = 0 })
	end

	-- Reverb "cavernoso" enquanto o vazio domina
	local reverbOriginal = SoundService.AmbientReverb
	SoundService.AmbientReverb = Enum.ReverbType.Hangar

	-- Restauração registada no Registry
	Estado.registry:Add(function()
		SoundService.AmbientReverb = reverbOriginal
		for _, dados in ipairs(capturados) do
			if dados.som and dados.som.Parent then
				TweenService:Create(dados.som, EASE.Suave(2.2), { Volume = dados.volume }):Play()
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- 06.2 . Sons do Vazio (assets nativos; se algum não carregar, o visual
--        continua perfeito)
--------------------------------------------------------------------------------
local SFX = {
	Drone   = "rbxassetid://9112854440",  -- zumbido grave contínuo
	Impacto = "rbxassetid://9125402735",  -- estrondo
	Rasgo   = "rbxassetid://9118823103",  -- rasgo / whoosh
}

local function tocarSom(id, volume, velocidade, loop, tempoVida)
	local s = Instance.new("Sound")
	s.SoundId       = id
	s.Volume        = volume or 0.5
	s.PlaybackSpeed = velocidade or 1
	s.Looped        = loop or false
	s.Parent        = SoundService
	s:Play()

	if Estado.registry then Estado.registry:Add(s) end
	if tempoVida then destruirApos(s, tempoVida) end
	return s
end

--==============================================================================
-- 07 . CÂMERA
--==============================================================================

--------------------------------------------------------------------------------
-- 07.1 . Camera shake procedural (3 oitavas de ruído senoidal) + FOV dinâmico.
--        BindToRenderStep numa prioridade DEPOIS da câmera garante que o
--        offset não é sobrescrito pelo sistema de câmera do Roblox.
--------------------------------------------------------------------------------
local function iniciarCamera()
	local fovOriginal = Camera.FieldOfView
	local semente     = aleatorio(0, 1000)

	RunService:BindToRenderStep("VoidCameraFX", Enum.RenderPriority.Camera.Value + 10, function(dt)
		if not Estado.ativo then return end

		local s = Estado.shake
		if s > 0.001 then
			local t = Estado.relogio

			-- Três frequências sobrepostas = movimento orgânico, não robótico
			local x = (math.sin(t * 27.3 + semente) * 0.6 + math.sin(t * 61.7) * 0.3 + math.sin(t * 113.1) * 0.1) * s
			local y = (math.cos(t * 31.1 + semente) * 0.6 + math.cos(t * 57.3) * 0.3 + math.cos(t * 127.7) * 0.1) * s
			local z = (math.sin(t * 19.7 + semente) * 0.5) * s

			Camera.CFrame = Camera.CFrame
				* CFrame.new(x * 0.9, y * 0.9, z * 0.35)
				* CFrame.Angles(math.rad(y * 1.4), math.rad(x * 1.4), math.rad(z * 2.2))
		end

		-- Decaimento natural (quem provoca o tremor volta a injetar valor)
		Estado.shake = Estado.shake * math.max(0, 1 - dt * 3.2)
	end)

	Estado.registry:Add(function()
		RunService:UnbindFromRenderStep("VoidCameraFX")
		TweenService:Create(Camera, EASE.Suave(1.6), { FieldOfView = fovOriginal }):Play()
	end)

	return fovOriginal
end

-- Adiciona tremor (o maior valor vence, evitando somas absurdas)
local function adicionarShake(quantidade)
	Estado.shake = math.max(Estado.shake, quantidade)
end

-- Anima o FOV suavemente
local function definirFOV(valor, tempo)
	animar(Camera, EASE.Suave(tempo or 1), { FieldOfView = valor }, true)
end

--==============================================================================
-- 08 . FASE 1 — INÍCIO
--      Silêncio, dessaturação, luzes a piscar, glitches e rachaduras no chão.
--==============================================================================

local function faseInicio(duracao)
	------------------------------------------------------------------
	-- 08.1 . O som do ambiente desaparece; o drone do vazio entra
	------------------------------------------------------------------
	silenciarAmbiente(duracao * 0.8)
	local drone = tocarSom(SFX.Drone, 0, 0.55, true)
	animar(drone, EASE.Suave(duracao), { Volume = 0.55 })
	tocarSom(SFX.Rasgo, 0.45, 0.7, false, 4)

	------------------------------------------------------------------
	-- 08.2 . Dessaturação + tom frio
	------------------------------------------------------------------
	animar(Post.cc, EASE.Suave(duracao), {
		Saturation = -0.72,
		Contrast   = 0.28,
		Brightness = -0.06,
		TintColor  = CONFIG.Cor.Frio,
	}, true)

	------------------------------------------------------------------
	-- 08.3 . Névoa escura fecha-se sobre o mundo
	------------------------------------------------------------------
	animar(Lighting, EASE.Suave(duracao * 1.3), {
		FogColor          = CONFIG.Cor.Escuro,
		FogStart          = 12,
		FogEnd            = 340,
		Ambient           = Color3.fromRGB(10, 6, 18),
		OutdoorAmbient    = Color3.fromRGB(14, 10, 26),
		ColorShift_Top    = CONFIG.Cor.Roxo,
		ColorShift_Bottom = CONFIG.Cor.Escuro,
	}, true)

	if Post.atm then
		animar(Post.atm, EASE.Suave(duracao * 1.4), {
			Density = 0.62,
			Haze    = 8,
			Glare   = 0.4,
			Color   = CONFIG.Cor.Escuro,
			Decay   = CONFIG.Cor.Vazio,
		}, true)
	end

	------------------------------------------------------------------
	-- 08.4 . Escurecimento e vinheta 2D
	------------------------------------------------------------------
	animar(UI.escuro, EASE.Suave(duracao), { BackgroundTransparency = 0.72 }, true)
	for _, faixa in ipairs(UI.vinheta) do
		animar(faixa, EASE.Suave(duracao), { BackgroundTransparency = 0.18 }, true)
	end

	------------------------------------------------------------------
	-- 08.5 . Blur + FOV: o mundo "recua" do jogador
	------------------------------------------------------------------
	animar(Post.blur, EASE.Suave(duracao * 0.5), { Size = 14 }, true)
	task.delay(duracao * 0.5, function()
		if Estado.ativo then animar(Post.blur, EASE.Suave(duracao * 0.5), { Size = 3 }, true) end
	end)
	definirFOV(Camera.FieldOfView + 14, duracao)

	------------------------------------------------------------------
	-- 08.6 . Glitches crescentes na tela
	------------------------------------------------------------------
	task.spawn(function()
		local t0 = os.clock()
		while Estado.ativo and os.clock() - t0 < duracao do
			pulsoDeGlitch(inteiro(2, 5), aleatorio(0.06, 0.16))
			adicionarShake(0.05 + Estado.intensidade * 0.15)
			task.wait(aleatorio(0.10, 0.35))
		end
	end)

	------------------------------------------------------------------
	-- 08.7 . RACHADURAS NA REALIDADE
	--        Linhas pretas brilhantes que se espalham pelo chão como
	--        vidro partido, com ramificações recursivas.
	------------------------------------------------------------------
	local rachaduras = {}

	local function criarRachadura(inicio, direcao, comprimento, largura, profundidade)
		local meio = inicio + direcao * (comprimento * 0.5)
		local fim  = inicio + direcao * comprimento

		-- Linha neon (cresce em Z a partir do centro)
		local linha = novaParte({
			Size         = Vector3.new(largura, 0.08, 0.05),
			CFrame       = CFrame.lookAt(meio, meio + direcao),
			Color        = CONFIG.Cor.Violeta,
			Material     = Enum.Material.Neon,
			Transparency = 0.05,
		})
		animar(linha, EASE.Saida(aleatorio(0.5, 1.1)), {
			Size = Vector3.new(largura, 0.08, comprimento),
		})

		-- Halo escuro em volta (contraste "preto brilhante")
		local halo = novaParte({
			Size         = Vector3.new(largura * 5, 0.05, 0.05),
			CFrame       = linha.CFrame * CFrame.new(0, -0.02, 0),
			Color        = CONFIG.Cor.Vazio,
			Material     = Enum.Material.SmoothPlastic,
			Transparency = 0.25,
		})
		animar(halo, EASE.Saida(aleatorio(0.6, 1.2)), {
			Size = Vector3.new(largura * 5, 0.05, comprimento * 1.05),
		})

		table.insert(rachaduras, linha)
		table.insert(rachaduras, halo)

		-- Ramificações (profundidade limitada = performance garantida)
		if profundidade > 0 and comprimento > 6 then
			for _ = 1, inteiro(1, 2) do
				local ang  = aleatorio(-0.9, 0.9)
				local nova = (CFrame.Angles(0, ang, 0) * CFrame.new(direcao)).Position.Unit
				task.delay(aleatorio(0.15, 0.4), function()
					if Estado.ativo then
						criarRachadura(fim, nova, comprimento * aleatorio(0.35, 0.6), largura * 0.7, profundidade - 1)
					end
				end)
			end
		end
		return linha
	end

	local baseChao = Vector3.new(Estado.centro.X, Estado.chaoY + 0.06, Estado.centro.Z)
	for i = 1, CONFIG.Rachaduras do
		local ang = (i / CONFIG.Rachaduras) * math.pi * 2 + aleatorio(-0.15, 0.15)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		task.delay((i / CONFIG.Rachaduras) * duracao * 0.6, function()
			if Estado.ativo then
				criarRachadura(baseChao + dir * 4, dir, aleatorio(20, CONFIG.Raio * 0.75), aleatorio(0.35, 0.9), 2)
			end
		end)
	end

	-- Pulsação das rachaduras enquanto a habilidade dura
	local fnRachaduras = addUpdater(function()
		local pulso = math.sin(Estado.relogio * 4.2) * 0.5 + 0.5
		for _, parte in ipairs(rachaduras) do
			if parte.Parent and parte.Material == Enum.Material.Neon then
				parte.Transparency = lerp(0.02, 0.45, pulso)
			end
		end
	end)
	Estado.registry:Add(function() removeUpdater(fnRachaduras) end)

	return rachaduras
end

--==============================================================================
-- 09 . FASE 2 — CORRUPÇÃO
--      Cubos, fragmentos flutuantes, distorção do ar, símbolos, esferas
--      orbitais e a sombra gigante do personagem.
--==============================================================================

local function faseCorrupcao(duracao)
	local criados = {}   -- objetos que o encerramento vai desfazer em poeira

	------------------------------------------------------------------
	-- 09.1 . CUBOS PRETOS emergindo do chão
	------------------------------------------------------------------
	local function nascerCubo(posicao, tamanho, atraso)
		task.delay(atraso, function()
			if not Estado.ativo then return end

			local chao = alturaDoSolo(posicao)
			local cubo = novaParte({
				Size = Vector3.new(tamanho, tamanho, tamanho),
				CFrame = CFrame.new(posicao.X, chao - tamanho, posicao.Z)
					* CFrame.Angles(aleatorio(0, 3), aleatorio(0, 3), aleatorio(0, 3)),
				Color        = CONFIG.Cor.Vazio,
				Material     = Enum.Material.Glass,
				Reflectance  = 0.35,
				Transparency = 0.05,
			})

			-- Arestas neon: aspeto de cristal do vazio
			local arestas = Instance.new("SelectionBox")
			arestas.Adornee             = cubo
			arestas.LineThickness       = 0.035
			arestas.Color3              = CONFIG.Cor.Violeta
			arestas.Transparency        = 0.15
			arestas.SurfaceTransparency = 1
			arestas.Parent              = cubo

			-- Sobe do chão com impacto
			animar(cubo, EASE.Saida(aleatorio(0.7, 1.4)), {
				CFrame = CFrame.new(posicao.X, chao + tamanho * aleatorio(0.25, 0.6), posicao.Z)
					* CFrame.Angles(aleatorio(0, 3), aleatorio(0, 3), aleatorio(0, 3)),
			})

			-- Poeira do nascimento
			local att = Instance.new("Attachment")
			att.Parent = cubo
			local po = Instance.new("ParticleEmitter")
			po.Texture        = CONFIG.Textura.Fumaca
			po.Color          = ColorSequence.new(CONFIG.Cor.Escuro, CONFIG.Cor.Roxo)
			po.Size           = NumberSequence.new(tamanho * 0.6, 0)
			po.Transparency   = NumberSequence.new(0.4, 1)
			po.Lifetime       = NumberRange.new(0.6, 1.4)
			po.Speed          = NumberRange.new(2, 7)
			po.SpreadAngle    = Vector2.new(180, 180)
			po.Rate           = 0
			po.LightEmission  = 0.35
			po.LightInfluence = 0
			po.Parent         = att
			po:Emit(14)

			-- Rotação lenta e eterna
			local giro = Vector3.new(aleatorio(-0.4, 0.4), aleatorio(-0.6, 0.6), aleatorio(-0.4, 0.4))
			local fn
			fn = addUpdater(function(dt)
				if not cubo.Parent then removeUpdater(fn) return end
				cubo.CFrame = cubo.CFrame * CFrame.Angles(giro.X * dt, giro.Y * dt, giro.Z * dt)
			end)
			Estado.registry:Add(function() removeUpdater(fn) end)

			table.insert(criados, cubo)
			adicionarShake(0.12)
		end)
	end

	for i = 1, CONFIG.Cubos do
		local pos = pontoNoDisco(Estado.centro, 10, CONFIG.Raio)
		nascerCubo(pos, aleatorio(2.5, 9), (i / CONFIG.Cubos) * duracao * 0.8)
	end

	------------------------------------------------------------------
	-- 09.2 . FRAGMENTOS DO TERRENO flutuando lentamente
	------------------------------------------------------------------
	for i = 1, CONFIG.Fragmentos do
		task.delay((i / CONFIG.Fragmentos) * duracao * 0.9, function()
			if not Estado.ativo then return end

			local pos  = pontoNoDisco(Estado.centro, 8, CONFIG.Raio * 0.95)
			local chao = alturaDoSolo(pos)

			local frag = novaParte({
				Size     = Vector3.new(aleatorio(3, 11), aleatorio(0.8, 3), aleatorio(3, 11)),
				CFrame   = CFrame.new(pos.X, chao - 0.3, pos.Z),
				Color    = CONFIG.Cor.Escuro,
				Material = Enum.Material.Slate,
			})

			-- Brasa roxa por baixo: a rocha está a ser drenada
			local brasa = novaParte({
				Size         = frag.Size * Vector3.new(0.9, 0.12, 0.9),
				CFrame       = frag.CFrame * CFrame.new(0, -frag.Size.Y * 0.55, 0),
				Color        = CONFIG.Cor.Roxo,
				Material     = Enum.Material.Neon,
				Transparency = 0.35,
			})

			local tempoSubida = aleatorio(2.5, 4.5)
			local alvoCF = CFrame.new(pos.X, chao + aleatorio(4, 26), pos.Z)
				* CFrame.Angles(aleatorio(-0.3, 0.3), aleatorio(-1, 1), aleatorio(-0.3, 0.3))

			animar(frag, EASE.Suave(tempoSubida), { CFrame = alvoCF })

			-- Flutuação orgânica: a brasa acompanha o fragmento todo o frame
			local fase = aleatorio(0, 6.28)
			local fn
			fn = addUpdater(function()
				if not frag.Parent then removeUpdater(fn) return end
				brasa.CFrame = frag.CFrame * CFrame.new(0, -frag.Size.Y * 0.55, 0)
				brasa.Transparency = lerp(0.2, 0.6, math.sin(Estado.relogio * 1.6 + fase) * 0.5 + 0.5)
			end)
			Estado.registry:Add(function() removeUpdater(fn) end)

			table.insert(criados, frag)
			table.insert(criados, brasa)
		end)
	end

	------------------------------------------------------------------
	-- 09.3 . DISTORÇÃO DO AR
	--        Cascas de vidro semi-transparentes que rodam em torno do
	--        jogador — refratam o cenário e simulam deformação térmica.
	------------------------------------------------------------------
	for i = 1, 3 do
		local casca = novaParte({
			Shape        = Enum.PartType.Ball,
			Size         = Vector3.new(1, 1, 1) * (CONFIG.Raio * (0.5 + i * 0.22)),
			CFrame       = CFrame.new(Estado.centro),
			Color        = Color3.fromRGB(120, 90, 190),
			Material     = Enum.Material.Glass,
			Transparency = 1,
			Reflectance  = 0.08,
		})
		animar(casca, EASE.Suave(duracao * 0.7), { Transparency = 0.93 })

		local velocidade = aleatorio(0.08, 0.2) * (i % 2 == 0 and -1 or 1)
		local fn
		fn = addUpdater(function()
			if not casca.Parent then removeUpdater(fn) return end
			local base = Estado.raiz and Estado.raiz.Position or Estado.centro
			casca.CFrame = CFrame.new(base)
				* CFrame.Angles(Estado.relogio * velocidade * 0.6, Estado.relogio * velocidade, 0)
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)
		table.insert(criados, casca)
	end

	-- Partículas de "ar corrompido" ao redor do jogador
	do
		local ancora = novaParte({
			Size         = Vector3.new(1, 1, 1),
			Transparency = 1,
			CFrame       = CFrame.new(Estado.centro),
		})
		local att = Instance.new("Attachment")
		att.Parent = ancora

		local ar = Instance.new("ParticleEmitter")
		ar.Texture = CONFIG.Textura.Fumaca
		ar.Color   = ColorSequence.new(CONFIG.Cor.Roxo, CONFIG.Cor.Vazio)
		ar.Size    = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 14),
			NumberSequenceKeypoint.new(1, 26),
		})
		ar.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.82),
			NumberSequenceKeypoint.new(1, 1),
		})
		ar.Lifetime       = NumberRange.new(2.5, 5)
		ar.Rate           = 14
		ar.Speed          = NumberRange.new(1, 6)
		ar.SpreadAngle    = Vector2.new(180, 180)
		ar.Rotation       = NumberRange.new(0, 360)
		ar.RotSpeed       = NumberRange.new(-25, 25)
		ar.LightEmission  = 0.25
		ar.LightInfluence = 0
		ar.Parent         = att

		local fn
		fn = addUpdater(function()
			if not ancora.Parent then removeUpdater(fn) return end
			ancora.CFrame = CFrame.new(Estado.raiz and Estado.raiz.Position or Estado.centro)
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)
		table.insert(criados, ancora)
	end

	------------------------------------------------------------------
	-- 09.4 . SÍMBOLOS DESCONHECIDOS que aparecem e somem
	------------------------------------------------------------------
	local function piscarSimbolo()
		if not Estado.ativo then return end

		local base = Estado.raiz and Estado.raiz.Position or Estado.centro
		local pos  = base + Vector3.new(
			aleatorio(-CONFIG.Raio * 0.7, CONFIG.Raio * 0.7),
			aleatorio(-4, 26),
			aleatorio(-CONFIG.Raio * 0.7, CONFIG.Raio * 0.7)
		)

		local marca = novaParte({
			Size         = Vector3.new(0.2, 0.2, 0.2),
			Transparency = 1,
			CFrame       = CFrame.new(pos),
		})

		local bb = Instance.new("BillboardGui")
		bb.Size           = UDim2.new(0, 260, 0, 260)
		bb.LightInfluence = 0
		bb.Parent         = marca

		local txt = Instance.new("TextLabel")
		txt.Size                   = UDim2.fromScale(1, 1)
		txt.BackgroundTransparency = 1
		txt.Font                   = Enum.Font.Antique
		txt.Text                   = escolher(CONFIG.Glifos)
		txt.TextColor3             = escolher({ CONFIG.Cor.Violeta, CONFIG.Cor.Brilho, CONFIG.Cor.Roxo })
		txt.TextScaled             = true
		txt.TextTransparency       = 1
		txt.Parent                 = bb

		local vida = aleatorio(0.25, 0.8)
		animar(txt, EASE.Saida(vida * 0.35), { TextTransparency = aleatorio(0.05, 0.3) })
		task.delay(vida * 0.45, function()
			if txt.Parent then
				animar(txt, EASE.Entrada(vida * 0.55), { TextTransparency = 1 })
			end
		end)
		animar(marca, EASE.Linear(vida), { CFrame = CFrame.new(pos + Vector3.new(0, aleatorio(2, 7), 0)) })
		destruirApos(marca, vida + 0.4)
	end

	task.spawn(function()
		while Estado.ativo do
			for _ = 1, inteiro(1, 3) do
				piscarSimbolo()
			end
			task.wait(aleatorio(0.18, 0.55))
		end
	end)

	------------------------------------------------------------------
	-- 09.5 . ESFERAS NEGRAS orbitando o jogador
	------------------------------------------------------------------
	for i = 1, CONFIG.EsferasOrbitais do
		local raioOrbita = aleatorio(9, 20)
		local velocidade = aleatorio(0.7, 1.6) * (i % 2 == 0 and -1 or 1)
		local inclinacao = aleatorio(-0.7, 0.7)
		local fase       = (i / CONFIG.EsferasOrbitais) * math.pi * 2
		local tamanho    = aleatorio(1.4, 3.4)

		local esfera = novaParte({
			Shape       = Enum.PartType.Ball,
			Size        = Vector3.new(0, 0, 0),
			Color       = CONFIG.Cor.Vazio,
			Material    = Enum.Material.SmoothPlastic,
			Reflectance = 0.25,
			CFrame      = CFrame.new(Estado.centro),
		})
		animar(esfera, EASE.Elastico(aleatorio(0.6, 1.2)), { Size = Vector3.new(tamanho, tamanho, tamanho) })

		-- Aura neon envolvente
		local aura = novaParte({
			Shape        = Enum.PartType.Ball,
			Size         = Vector3.new(tamanho, tamanho, tamanho) * 1.35,
			Color        = CONFIG.Cor.Roxo,
			Material     = Enum.Material.Neon,
			Transparency = 0.75,
			CFrame       = esfera.CFrame,
		})

		-- Rasto de partículas
		local att = Instance.new("Attachment")
		att.Parent = esfera
		local rasto = Instance.new("ParticleEmitter")
		rasto.Texture        = CONFIG.Textura.Faisca
		rasto.Color          = ColorSequence.new(CONFIG.Cor.Violeta, CONFIG.Cor.Vazio)
		rasto.Size           = NumberSequence.new(tamanho * 0.7, 0)
		rasto.Transparency   = NumberSequence.new(0.3, 1)
		rasto.Lifetime       = NumberRange.new(0.4, 0.9)
		rasto.Rate           = 26
		rasto.Speed          = NumberRange.new(0, 1)
		rasto.LightEmission  = 1
		rasto.LightInfluence = 0
		rasto.Parent         = att

		local fn
		fn = addUpdater(function()
			if not esfera.Parent then removeUpdater(fn) return end
			local centro = Estado.raiz and (Estado.raiz.Position + Vector3.new(0, 2, 0)) or Estado.centro
			local ang    = Estado.relogio * velocidade + fase
			local offset = Vector3.new(
				math.cos(ang) * raioOrbita,
				math.sin(ang * 1.7) * raioOrbita * inclinacao,
				math.sin(ang) * raioOrbita
			)
			esfera.CFrame = CFrame.new(centro + offset)
			aura.CFrame   = esfera.CFrame
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)

		table.insert(criados, esfera)
		table.insert(criados, aura)
	end

	------------------------------------------------------------------
	-- 09.6 . SOMBRA GIGANTE do personagem
	--        Um disco escuro que cresce muito além do tamanho normal
	--        e segue o jogador pelo chão.
	------------------------------------------------------------------
	do
		local sombra = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(0.12, 6, 6),
			Color        = CONFIG.Cor.Vazio,
			Material     = Enum.Material.SmoothPlastic,
			Transparency = 0.25,
			CFrame       = CFrame.new(Estado.centro) * CFrame.Angles(0, 0, math.rad(90)),
		})

		local halo = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(0.06, 7, 7),
			Color        = CONFIG.Cor.Roxo,
			Material     = Enum.Material.Neon,
			Transparency = 0.8,
			CFrame       = sombra.CFrame,
		})

		local alvo = aleatorio(52, 68)
		animar(sombra, EASE.Suave(duracao), { Size = Vector3.new(0.12, alvo, alvo), Transparency = 0.08 })
		animar(halo,   EASE.Suave(duracao), { Size = Vector3.new(0.06, alvo * 1.15, alvo * 1.15) })

		local fn
		fn = addUpdater(function()
			if not sombra.Parent then removeUpdater(fn) return end
			local base = Estado.raiz and Estado.raiz.Position or Estado.centro
			local y    = Estado.chaoY + 0.12
			-- Cilindro deitado (rotação de 90° em Z) = disco no chão
			sombra.CFrame = CFrame.new(base.X, y, base.Z) * CFrame.Angles(0, 0, math.rad(90))
			halo.CFrame   = CFrame.new(base.X, y - 0.03, base.Z) * CFrame.Angles(0, 0, math.rad(90))
			halo.Transparency = lerp(0.65, 0.92, math.sin(Estado.relogio * 2.1) * 0.5 + 0.5)
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)

		table.insert(criados, sombra)
		table.insert(criados, halo)
	end

	------------------------------------------------------------------
	-- 09.7 . Reforço de pós-processamento nesta fase
	------------------------------------------------------------------
	animar(Post.cc, EASE.Suave(duracao), {
		Saturation = -0.88,
		Contrast   = 0.42,
		TintColor  = Color3.fromRGB(150, 140, 210),
	}, true)
	animar(Post.dof, EASE.Suave(duracao), { FarIntensity = 0.35, InFocusRadius = 42 }, true)
	animar(Post.sun, EASE.Suave(duracao), { Intensity = 0.11 }, true)
	definirFOV(Camera.FieldOfView + 6, duracao)

	-- Tremor de fundo constante enquanto a habilidade dura
	task.spawn(function()
		while Estado.ativo do
			adicionarShake(0.18 + Estado.intensidade * 0.25)
			task.wait(0.08)
		end
	end)

	return criados
end

--==============================================================================
-- 10 . FASE 3 — MANIFESTAÇÃO
--      O olho cósmico, tentáculos de fumaça, portais e mãos gigantes.
--==============================================================================

local Olho = nil   -- referência partilhada com a fase de ataque

--------------------------------------------------------------------------------
-- 10.1 . O OLHO CÓSMICO
--        Esfera gigante no céu, com íris/pupila que seguem EXATAMENTE o
--        jogador, e pálpebras que abrem e fecham.
--------------------------------------------------------------------------------
local function criarOlho()
	local R      = CONFIG.RaioOlho
	local centro = Estado.centro + Vector3.new(0, CONFIG.AlturaOlho, -CONFIG.AlturaOlho * 0.35)

	local modelo = Instance.new("Model")
	modelo.Name   = "OlhoCosmico"
	modelo.Parent = Estado.pasta

	-- Esclera (o "branco" do olho — aqui, negro-violeta translúcido)
	local esclera = novaParte({
		Parent       = modelo,
		Shape        = Enum.PartType.Ball,
		Size         = Vector3.new(R, R, R) * 2,
		CFrame       = CFrame.new(centro),
		Color        = CONFIG.Cor.Escuro,
		Material     = Enum.Material.Glass,
		Transparency = 1,
		Reflectance  = 0.12,
	})

	-- Corona externa
	local corona = novaParte({
		Parent       = modelo,
		Shape        = Enum.PartType.Ball,
		Size         = Vector3.new(R, R, R) * 2.45,
		CFrame       = CFrame.new(centro),
		Color        = CONFIG.Cor.Roxo,
		Material     = Enum.Material.Neon,
		Transparency = 1,
	})

	-- Íris (disco neon)
	local iris = novaParte({
		Parent       = modelo,
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(2, R * 1.05, R * 1.05),
		CFrame       = CFrame.new(centro),
		Color        = CONFIG.Cor.Violeta,
		Material     = Enum.Material.Neon,
		Transparency = 1,
	})

	-- Anel interior (detalhe da íris)
	local anel = novaParte({
		Parent       = modelo,
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(2.4, R * 0.72, R * 0.72),
		CFrame       = CFrame.new(centro),
		Color        = CONFIG.Cor.Brilho,
		Material     = Enum.Material.Neon,
		Transparency = 1,
	})

	-- Pupila (escuridão absoluta)
	local pupila = novaParte({
		Parent       = modelo,
		Shape        = Enum.PartType.Ball,
		Size         = Vector3.new(R, R, R) * 0.44,
		CFrame       = CFrame.new(centro),
		Color        = Color3.new(0, 0, 0),
		Material     = Enum.Material.SmoothPlastic,
		Transparency = 1,
		Reflectance  = 0,
	})

	-- Pálpebras: dois grandes blocos que deslizam para cobrir o olho
	local function criarPalpebra(sinal)
		return novaParte({
			Parent       = modelo,
			Size         = Vector3.new(R * 3.2, R * 1.6, R * 3.2),
			CFrame       = CFrame.new(centro + Vector3.new(0, sinal * R * 1.9, 0)),
			Color        = CONFIG.Cor.Vazio,
			Material     = Enum.Material.SmoothPlastic,
			Transparency = 1,
		})
	end
	local palpebraCima  = criarPalpebra(1)
	local palpebraBaixo = criarPalpebra(-1)

	-- Luz do olho (ilumina o mundo abaixo)
	local luz = Instance.new("PointLight")
	luz.Color      = CONFIG.Cor.Violeta
	luz.Range      = 60
	luz.Brightness = 0
	luz.Parent     = pupila

	-- Partículas de energia à volta do olho
	local attEsc = Instance.new("Attachment")
	attEsc.Parent = esclera
	local energia = Instance.new("ParticleEmitter")
	energia.Texture        = CONFIG.Textura.Faisca
	energia.Color          = ColorSequence.new(CONFIG.Cor.Brilho, CONFIG.Cor.Roxo)
	energia.Size           = NumberSequence.new(28, 0)
	energia.Transparency   = NumberSequence.new(0.25, 1)
	energia.Lifetime       = NumberRange.new(1.4, 3)
	energia.Rate           = 0
	energia.Speed          = NumberRange.new(20, 70)
	energia.SpreadAngle    = Vector2.new(180, 180)
	energia.LightEmission  = 1
	energia.LightInfluence = 0
	energia.Parent         = attEsc

	Olho = {
		modelo    = modelo,
		centro    = centro,
		raio      = R,
		esclera   = esclera,
		corona    = corona,
		iris      = iris,
		anel      = anel,
		pupila    = pupila,
		palpCima  = palpebraCima,
		palpBaixo = palpebraBaixo,
		luz       = luz,
		energia   = energia,
		abertura  = driver(0, 1, EASE.Saida(3.2)),   -- 0 = fechado, 1 = aberto
	}

	------------------------------------------------------------------
	-- Atualização por frame: a pupila segue EXATAMENTE o jogador
	------------------------------------------------------------------
	local fn
	fn = addUpdater(function()
		if not esclera.Parent then removeUpdater(fn) return end

		local a    = clamp(Olho.abertura.Value, 0, 1)
		local alvo = Estado.raiz and Estado.raiz.Position or Estado.centro

		-- Direção do centro do olho até ao jogador
		local dir = alvo - centro
		if dir.Magnitude < 0.01 then
			dir = Vector3.new(0, -1, 0)
		end
		dir = dir.Unit

		-- Íris e pupila colam-se à superfície da esfera nessa direção
		iris.CFrame   = CFrame.lookAt(centro + dir * (R * 0.90), alvo) * CFrame.Angles(0, math.rad(90), 0)
		anel.CFrame   = CFrame.lookAt(centro + dir * (R * 0.96), alvo) * CFrame.Angles(0, math.rad(90), 0)
		pupila.CFrame = CFrame.new(centro + dir * R)

		-- Dilatação da pupila (respiração de terror)
		local dil = 0.34 + math.sin(Estado.relogio * 1.9) * 0.035 + Estado.intensidade * 0.10
		pupila.Size = Vector3.new(R, R, R) * dil * a

		-- Transparências controladas pela abertura
		esclera.Transparency = lerp(1, 0.35, a)
		corona.Transparency  = lerp(1, 0.86, a)
		iris.Transparency    = lerp(1, 0.06, a)
		anel.Transparency    = lerp(1, 0.40, a)
		pupila.Transparency  = lerp(1, 0.00, a)
		luz.Brightness       = lerp(0, 3.5, a)

		-- Pálpebras deslizam conforme a abertura
		palpebraCima.CFrame        = CFrame.new(centro + Vector3.new(0, lerp(R * 0.65, R * 2.0, a), 0))
		palpebraBaixo.CFrame       = CFrame.new(centro - Vector3.new(0, lerp(R * 0.65, R * 2.0, a), 0))
		palpebraCima.Transparency  = lerp(0, 1, clamp((a - 0.85) / 0.15, 0, 1))
		palpebraBaixo.Transparency = palpebraCima.Transparency

		-- Corona pulsa lentamente
		local pulso = 1 + math.sin(Estado.relogio * 1.15) * 0.045
		corona.Size = Vector3.new(R, R, R) * 2.45 * pulso * a
	end)
	Estado.registry:Add(function() removeUpdater(fn) end)

	return Olho
end

--------------------------------------------------------------------------------
-- 10.2 . TENTÁCULOS DE FUMAÇA
--        Correntes de segmentos que descem lentamente do céu, ondulando
--        com ruído senoidal e cobertas de fumaça escura.
--------------------------------------------------------------------------------
local function criarTentaculos(quantidade)
	local tentaculos = {}

	for t = 1, quantidade do
		local ang    = (t / quantidade) * math.pi * 2 + aleatorio(-0.3, 0.3)
		local distXZ = aleatorio(CONFIG.Raio * 0.35, CONFIG.Raio * 1.05)
		local baseXZ = Estado.centro + Vector3.new(math.cos(ang) * distXZ, 0, math.sin(ang) * distXZ)
		local topoY  = Estado.chaoY + aleatorio(190, 300)
		local segs   = CONFIG.SegmentosTentac
		local espessuraBase = aleatorio(4, 9)

		local partes = {}
		for s = 1, segs do
			local prog  = s / segs
			local parte = novaParte({
				Shape        = Enum.PartType.Ball,
				Size         = Vector3.new(1, 1, 1) * lerp(espessuraBase, espessuraBase * 0.22, prog),
				Color        = CONFIG.Cor.Vazio,
				Material     = Enum.Material.SmoothPlastic,
				Transparency = 1,
				CFrame       = CFrame.new(baseXZ.X, topoY, baseXZ.Z),
			})

			-- Fumaça em segmentos alternados (metade do custo, mesmo efeito)
			if s % 2 == 0 then
				local att = Instance.new("Attachment")
				att.Parent = parte
				local fumo = Instance.new("ParticleEmitter")
				fumo.Texture = CONFIG.Textura.Fumaca
				fumo.Color   = ColorSequence.new(CONFIG.Cor.Vazio, CONFIG.Cor.Roxo)
				fumo.Size    = NumberSequence.new(parte.Size.X * 2.4, parte.Size.X * 5)
				fumo.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.2, 0.45),
					NumberSequenceKeypoint.new(1, 1),
				})
				fumo.Lifetime       = NumberRange.new(1.2, 2.6)
				fumo.Rate           = 9
				fumo.Speed          = NumberRange.new(0.5, 3)
				fumo.SpreadAngle    = Vector2.new(60, 60)
				fumo.Rotation       = NumberRange.new(0, 360)
				fumo.RotSpeed       = NumberRange.new(-40, 40)
				fumo.LightEmission  = 0.15
				fumo.LightInfluence = 0
				fumo.Parent         = att
			end

			table.insert(partes, parte)
		end

		local desc      = driver(0, 1, EASE.Sine(aleatorio(3.5, 5.5)))
		local fase      = aleatorio(0, 6.28)
		local amplitude = aleatorio(6, 16)

		local fn
		fn = addUpdater(function()
			if not partes[1].Parent then removeUpdater(fn) return end

			local p       = clamp(desc.Value, 0, 1)
			local alcance = lerp(0, topoY - (Estado.chaoY + 18), p)

			for s, parte in ipairs(partes) do
				local prog  = (s - 1) / (#partes - 1)
				local y     = topoY - alcance * prog
				-- Ondulação senoidal composta (movimento de verme cósmico)
				local ondaX = math.sin(Estado.relogio * 1.25 + fase + prog * 4.2) * amplitude * prog
				local ondaZ = math.cos(Estado.relogio * 1.05 + fase + prog * 3.6) * amplitude * prog
				parte.CFrame       = CFrame.new(baseXZ.X + ondaX, y, baseXZ.Z + ondaZ)
				parte.Transparency = lerp(1, 0.10, clamp(p * 2 - prog, 0, 1))
			end
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)

		table.insert(tentaculos, { partes = partes, driver = desc })
	end

	return tentaculos
end

--------------------------------------------------------------------------------
-- 10.3 . MÃOS GIGANTES DE ENERGIA tentando sair dos portais
--------------------------------------------------------------------------------
local function criarMao(portalCF, escala, registo)
	local mao = Instance.new("Model")
	mao.Name   = "MaoDoVazio"
	mao.Parent = Estado.pasta

	-- Palma
	local palma = novaParte({
		Parent       = mao,
		Size         = Vector3.new(9, 2.4, 11) * escala,
		Color        = CONFIG.Cor.Violeta,
		Material     = Enum.Material.ForceField,
		Transparency = 1,
		CFrame       = portalCF,
	})

	-- Núcleo escuro dentro da palma (dá volume)
	local nucleo = novaParte({
		Parent       = mao,
		Size         = Vector3.new(8, 1.6, 10) * escala,
		Color        = CONFIG.Cor.Vazio,
		Material     = Enum.Material.SmoothPlastic,
		Transparency = 1,
		CFrame       = portalCF,
	})

	-- 5 dedos, cada um com 3 falanges
	local dedos        = {}
	local offsets      = { -3.4, -1.7, 0, 1.7, 3.4 }
	local comprimentos = { 0.75, 0.95, 1.0, 0.9, 0.62 }

	for d = 1, 5 do
		local falanges = {}
		for _ = 1, 3 do
			table.insert(falanges, novaParte({
				Parent       = mao,
				Size         = Vector3.new(1.7, 1.7, 4.2 * comprimentos[d]) * escala,
				Color        = CONFIG.Cor.Violeta,
				Material     = Enum.Material.ForceField,
				Transparency = 1,
				CFrame       = portalCF,
			}))
		end
		table.insert(dedos, {
			falanges    = falanges,
			offset      = offsets[d] * escala,
			comprimento = comprimentos[d],
		})
	end

	-- Brilho geral da mão
	local luz = Instance.new("PointLight")
	luz.Color      = CONFIG.Cor.Violeta
	luz.Range      = 34 * escala
	luz.Brightness = 2.2
	luz.Parent     = palma

	local subida = driver(0, 1, TweenInfo.new(aleatorio(2.2, 3.4), Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	local fase   = aleatorio(0, 6.28)

	local fn
	fn = addUpdater(function()
		if not palma.Parent then removeUpdater(fn) return end

		local p   = clamp(subida.Value, 0, 1)
		local vis = clamp(p * 1.8, 0, 1)

		-- A mão sobe do portal e inclina-se, como se agarrasse o ar
		local altura  = lerp(-8, 26, p) * escala
		local inclina = math.sin(Estado.relogio * 0.8 + fase) * 0.12
		local baseCF  = portalCF
			* CFrame.new(0, altura, 0)
			* CFrame.Angles(inclina, Estado.relogio * 0.12 + fase, inclina * 0.6)

		palma.CFrame  = baseCF
		nucleo.CFrame = baseCF

		-- Abrir/fechar dos dedos (movimento de garra)
		local garra = (math.sin(Estado.relogio * 1.1 + fase) * 0.5 + 0.5) * 0.9

		for _, dedo in ipairs(dedos) do
			local cf = baseCF * CFrame.new(dedo.offset, 0.6 * escala, -5.2 * escala)
			for f, falange in ipairs(dedo.falanges) do
				local curva = -garra * (0.42 + f * 0.14)
				cf = cf * CFrame.Angles(curva, 0, 0) * CFrame.new(0, 0, -3.9 * dedo.comprimento * escala)
				falange.CFrame       = cf * CFrame.new(0, 0, 1.9 * dedo.comprimento * escala)
				falange.Transparency = lerp(1, 0.22, vis)
			end
		end

		palma.Transparency  = lerp(1, 0.25, vis)
		nucleo.Transparency = lerp(1, 0.35, vis)
	end)
	Estado.registry:Add(function() removeUpdater(fn) end)

	table.insert(registo, { modelo = mao, driver = subida })
	return mao
end

--------------------------------------------------------------------------------
-- 10.4 . PORTAIS NEGROS
--------------------------------------------------------------------------------
local function criarPortais(quantidade)
	local portais = {}

	for i = 1, quantidade do
		local ang  = (i / quantidade) * math.pi * 2 + aleatorio(-0.25, 0.25)
		local dist = aleatorio(CONFIG.Raio * 0.45, CONFIG.Raio)
		local pos  = Estado.centro + Vector3.new(math.cos(ang) * dist, 0, math.sin(ang) * dist)
		local chao = alturaDoSolo(pos)
		local cf   = CFrame.new(pos.X, chao + 0.35, pos.Z)
		local raio = aleatorio(14, 26)

		-- Disco negro (o "buraco")
		local buraco = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(0.4, 0, 0),
			Color        = Color3.new(0, 0, 0),
			Material     = Enum.Material.SmoothPlastic,
			Transparency = 0,
			CFrame       = cf * CFrame.Angles(0, 0, math.rad(90)),
		})

		-- Anel de energia
		local anel = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(0.25, 0, 0),
			Color        = CONFIG.Cor.Violeta,
			Material     = Enum.Material.Neon,
			Transparency = 0.15,
			CFrame       = cf * CFrame.Angles(0, 0, math.rad(90)),
		})

		-- Vórtice de partículas subindo do portal
		local att = Instance.new("Attachment")
		att.Parent = buraco
		local vortice = Instance.new("ParticleEmitter")
		vortice.Texture = CONFIG.Textura.Fumaca
		vortice.Color   = ColorSequence.new(CONFIG.Cor.Roxo, CONFIG.Cor.Vazio)
		vortice.Size    = NumberSequence.new(raio * 0.35, raio * 0.9)
		vortice.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		vortice.Lifetime      = NumberRange.new(1.4, 3)
		vortice.Rate          = 16
		vortice.Speed         = NumberRange.new(6, 16)
		vortice.SpreadAngle   = Vector2.new(22, 22)
		vortice.Acceleration  = Vector3.new(0, 6, 0)
		vortice.LightEmission = 0.5
		vortice.LightInfluence = 0
		vortice.Parent        = att

		-- Abertura do portal
		animar(buraco, EASE.Saida(aleatorio(1.0, 1.8)), { Size = Vector3.new(0.4, raio, raio) })
		animar(anel,   EASE.Saida(aleatorio(1.0, 1.8)), { Size = Vector3.new(0.25, raio * 1.16, raio * 1.16) })

		-- Rotação eterna do anel + pulsação
		local fn
		fn = addUpdater(function()
			if not anel.Parent then removeUpdater(fn) return end
			anel.CFrame = cf
				* CFrame.new(0, -0.05, 0)
				* CFrame.Angles(0, 0, math.rad(90))
				* CFrame.Angles(Estado.relogio * 1.4, 0, 0)
			anel.Transparency = lerp(0.05, 0.4, math.sin(Estado.relogio * 3 + i) * 0.5 + 0.5)
		end)
		Estado.registry:Add(function() removeUpdater(fn) end)

		table.insert(portais, { buraco = buraco, anel = anel, cf = cf, raio = raio })

		-- A maioria dos portais expele uma mão gigante
		if i % 3 ~= 0 then
			task.delay(aleatorio(0.8, 2.0), function()
				if Estado.ativo then
					criarMao(cf, clamp(raio / 18, 0.7, 1.8), portais)
				end
			end)
		end

		adicionarShake(0.3)
	end

	return portais
end

--------------------------------------------------------------------------------
-- 10.5 . Orquestração da manifestação
--------------------------------------------------------------------------------
local function faseManifestacao(duracao)
	tocarSom(SFX.Impacto, 0.7, 0.45, false, 8)
	flashDeTela(CONFIG.Cor.Violeta, 0.5, 1.1)
	adicionarShake(1.6)
	pulsoDeGlitch(16, 0.25)

	-- O céu abre-se
	local olho    = criarOlho()
	local tentacs = criarTentaculos(CONFIG.Tentaculos)
	local portais = {}

	task.delay(1.4, function()
		if Estado.ativo then
			portais = criarPortais(CONFIG.Portais)
		end
	end)

	-- Explosão de energia no momento da abertura
	task.delay(0.6, function()
		if olho.energia and olho.energia.Parent then olho.energia:Emit(90) end
	end)

	-- Título cinematográfico
	animar(UI.titulo, EASE.Saida(1.4), { TextTransparency = 0.05, TextStrokeTransparency = 0.4 }, true)
	task.delay(2.8, function()
		if UI.titulo and UI.titulo.Parent then
			animar(UI.titulo, EASE.Entrada(1.6), { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)

	-- Pós-processamento: contraste extremo, mundo mais escuro
	animar(Post.cc, EASE.Suave(duracao), {
		Saturation = -0.95,
		Contrast   = 0.62,
		Brightness = -0.10,
		TintColor  = Color3.fromRGB(170, 150, 255),
	}, true)
	animar(Post.blur, EASE.Suave(1.2), { Size = 9 }, true)
	task.delay(1.2, function()
		if Estado.ativo then animar(Post.blur, EASE.Suave(2), { Size = 2.5 }, true) end
	end)
	animar(Post.dof, EASE.Suave(duracao), { FarIntensity = 0.55, InFocusRadius = 28 }, true)
	definirFOV(math.min(Camera.FieldOfView + 10, 110), 2.2)

	-- Névoa fecha ainda mais
	animar(Lighting, EASE.Suave(duracao), { FogEnd = 220, FogStart = 6 }, true)

	return {
		olho       = olho,
		tentaculos = tentacs,
		portaisRef = function() return portais end,
	}
end

--==============================================================================
-- 11 . FASE 4 — ATAQUE
--      Feixes escuros, explosões roxas e pretas, corrupção do terreno,
--      cubos nascendo das crateras e relâmpagos escuros no céu.
--==============================================================================

--------------------------------------------------------------------------------
-- 11.1 . Explosão de energia roxa e preta
--------------------------------------------------------------------------------
local function explosao(posicao, escala)
	escala = escala or 1

	-- Núcleo brilhante
	local nucleo = novaParte({
		Shape        = Enum.PartType.Ball,
		Size         = Vector3.new(2, 2, 2) * escala,
		CFrame       = CFrame.new(posicao),
		Color        = CONFIG.Cor.Brilho,
		Material     = Enum.Material.Neon,
		Transparency = 0,
	})
	animar(nucleo, EASE.Explosao(0.55), {
		Size         = Vector3.new(30, 30, 30) * escala,
		Transparency = 1,
	})
	destruirApos(nucleo, 0.9)

	-- Bola de escuridão que engole o clarão
	local escuridao = novaParte({
		Shape        = Enum.PartType.Ball,
		Size         = Vector3.new(1, 1, 1) * escala,
		CFrame       = CFrame.new(posicao),
		Color        = CONFIG.Cor.Vazio,
		Material     = Enum.Material.SmoothPlastic,
		Transparency = 0.1,
	})
	animar(escuridao, EASE.Explosao(0.9), {
		Size         = Vector3.new(22, 22, 22) * escala,
		Transparency = 1,
	})
	destruirApos(escuridao, 1.1)

	-- Onda de choque horizontal
	local onda = novaParte({
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(0.6, 3, 3) * escala,
		CFrame       = CFrame.new(posicao) * CFrame.Angles(0, 0, math.rad(90)),
		Color        = CONFIG.Cor.Violeta,
		Material     = Enum.Material.Neon,
		Transparency = 0.15,
	})
	animar(onda, EASE.Explosao(0.85), {
		Size         = Vector3.new(0.25, 52 * escala, 52 * escala),
		Transparency = 1,
	})
	destruirApos(onda, 1.0)

	-- Partículas procedurais: detritos + faíscas.
	-- Ficam num pequeno âncora invisível que sobrevive ao clarão, para que
	-- as partículas completem o seu ciclo de vida antes de desaparecer.
	local ancora = novaParte({
		Size         = Vector3.new(0.2, 0.2, 0.2),
		CFrame       = CFrame.new(posicao),
		Transparency = 1,
	})
	destruirApos(ancora, 2.6)

	local att = Instance.new("Attachment")
	att.Parent = ancora

	local detritos = Instance.new("ParticleEmitter")
	detritos.Texture = CONFIG.Textura.Explosao
	detritos.Color   = ColorSequence.new({
		ColorSequenceKeypoint.new(0, CONFIG.Cor.Brilho),
		ColorSequenceKeypoint.new(0.4, CONFIG.Cor.Roxo),
		ColorSequenceKeypoint.new(1, CONFIG.Cor.Vazio),
	})
	detritos.Size         = NumberSequence.new(9 * escala, 22 * escala)
	detritos.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	detritos.Lifetime       = NumberRange.new(0.6, 1.6)
	detritos.Rate           = 0
	detritos.Speed          = NumberRange.new(18, 60)
	detritos.SpreadAngle    = Vector2.new(180, 180)
	detritos.Acceleration   = Vector3.new(0, -28, 0)
	detritos.LightEmission  = 0.85
	detritos.LightInfluence = 0
	detritos.Parent         = att
	detritos:Emit(math.floor(26 * escala))

	local faiscas = Instance.new("ParticleEmitter")
	faiscas.Texture        = CONFIG.Textura.Faisca
	faiscas.Color          = ColorSequence.new(CONFIG.Cor.Brilho, CONFIG.Cor.Violeta)
	faiscas.Size           = NumberSequence.new(3 * escala, 0)
	faiscas.Transparency   = NumberSequence.new(0.1, 1)
	faiscas.Lifetime       = NumberRange.new(0.5, 1.3)
	faiscas.Rate           = 0
	faiscas.Speed          = NumberRange.new(30, 95)
	faiscas.SpreadAngle    = Vector2.new(180, 180)
	faiscas.Acceleration   = Vector3.new(0, -55, 0)
	faiscas.LightEmission  = 1
	faiscas.LightInfluence = 0
	faiscas.Parent         = att
	faiscas:Emit(math.floor(34 * escala))

	-- Clarão dinâmico
	local luz = Instance.new("PointLight")
	luz.Color      = CONFIG.Cor.Violeta
	luz.Range      = 46 * escala
	luz.Brightness = 6
	luz.Parent     = nucleo
	animar(luz, EASE.Saida(0.6), { Brightness = 0, Range = 8 })

	return nucleo
end

--------------------------------------------------------------------------------
-- 11.2 . Mancha de corrupção que consome o terreno
--------------------------------------------------------------------------------
local function corromperTerreno(posicao, raio)
	local chao = alturaDoSolo(posicao)

	-- Cratera escura
	local mancha = novaParte({
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(0.25, 1, 1),
		CFrame       = CFrame.new(posicao.X, chao + 0.08, posicao.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color        = CONFIG.Cor.Vazio,
		Material     = Enum.Material.SmoothPlastic,
		Transparency = 0.02,
	})
	animar(mancha, EASE.Saida(1.2), { Size = Vector3.new(0.25, raio * 2, raio * 2) })

	-- Bordo neon a arder
	local bordo = novaParte({
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(0.18, 1, 1),
		CFrame       = CFrame.new(posicao.X, chao + 0.05, posicao.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color        = CONFIG.Cor.Roxo,
		Material     = Enum.Material.Neon,
		Transparency = 0.25,
	})
	animar(bordo, EASE.Saida(1.35), { Size = Vector3.new(0.18, raio * 2.35, raio * 2.35) })

	return { mancha, bordo }
end

--------------------------------------------------------------------------------
-- 11.3 . Feixe escuro disparado pelo olho
--------------------------------------------------------------------------------
local function dispararFeixe(alvoXZ, corrompidos)
	if not Olho or not Olho.pupila.Parent then return end

	local origem = Olho.pupila.Position
	local chao   = alturaDoSolo(alvoXZ)
	local alvo   = Vector3.new(alvoXZ.X, chao, alvoXZ.Z)

	------------------------------------------------------------------
	-- Aviso de mira no chão antes do impacto (leitura visual AAA)
	------------------------------------------------------------------
	local mira = novaParte({
		Shape        = Enum.PartType.Cylinder,
		Size         = Vector3.new(0.2, 22, 22),
		CFrame       = CFrame.new(alvo + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color        = CONFIG.Cor.Violeta,
		Material     = Enum.Material.Neon,
		Transparency = 0.55,
	})
	animar(mira, EASE.Linear(0.35), { Size = Vector3.new(0.2, 6, 6), Transparency = 0.15 })

	task.delay(0.36, function()
		if mira.Parent then mira:Destroy() end
		if not Estado.ativo then return end

		--------------------------------------------------------------
		-- O feixe: cilindro do olho até ao chão
		--------------------------------------------------------------
		local dir  = alvo - origem
		local dist = dir.Magnitude
		local meio = origem + dir * 0.5

		local feixe = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(dist, 0.4, 0.4),
			CFrame       = CFrame.lookAt(meio, alvo) * CFrame.Angles(0, math.rad(90), 0),
			Color        = CONFIG.Cor.Vazio,
			Material     = Enum.Material.Neon,
			Transparency = 0.05,
		})
		local aura = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(dist, 1.4, 1.4),
			CFrame       = feixe.CFrame,
			Color        = CONFIG.Cor.Violeta,
			Material     = Enum.Material.Neon,
			Transparency = 0.45,
		})

		animar(feixe, EASE.Saida(0.18), { Size = Vector3.new(dist, 5.5, 5.5) })
		animar(aura,  EASE.Saida(0.18), { Size = Vector3.new(dist, 13, 13) })
		task.delay(0.2, function()
			if feixe.Parent then animar(feixe, EASE.Entrada(0.35), { Size = Vector3.new(dist, 0.1, 0.1), Transparency = 1 }) end
			if aura.Parent  then animar(aura,  EASE.Entrada(0.40), { Size = Vector3.new(dist, 0.1, 0.1), Transparency = 1 }) end
		end)
		destruirApos(feixe, 0.8)
		destruirApos(aura, 0.9)

		--------------------------------------------------------------
		-- Impacto: explosão + corrupção + cubos + tremor
		--------------------------------------------------------------
		local escala = aleatorio(0.8, 1.7)
		explosao(alvo + Vector3.new(0, 2, 0), escala)

		for _, parte in ipairs(corromperTerreno(alvo, aleatorio(10, 22) * escala)) do
			table.insert(corrompidos, parte)
		end

		-- Cubos negros continuam a surgir das explosões
		for _ = 1, inteiro(1, 3) do
			local pos = alvo + Vector3.new(aleatorio(-12, 12), 0, aleatorio(-12, 12))
			local tam = aleatorio(2, 7)

			local cubo = novaParte({
				Size        = Vector3.new(tam, tam, tam),
				CFrame      = CFrame.new(pos.X, chao, pos.Z),
				Color       = CONFIG.Cor.Vazio,
				Material    = Enum.Material.Glass,
				Reflectance = 0.3,
			})
			local caixa = Instance.new("SelectionBox")
			caixa.Adornee             = cubo
			caixa.LineThickness       = 0.03
			caixa.Color3              = CONFIG.Cor.Violeta
			caixa.SurfaceTransparency = 1
			caixa.Parent              = cubo

			animar(cubo, EASE.Elastico(aleatorio(0.5, 1.0)), {
				CFrame = CFrame.new(pos.X, chao + tam * aleatorio(0.4, 1.6), pos.Z)
					* CFrame.Angles(aleatorio(0, 3), aleatorio(0, 3), aleatorio(0, 3)),
			})
			table.insert(corrompidos, cubo)
		end

		-- Tremor proporcional à distância do jogador (feedback físico)
		local base = Estado.raiz and Estado.raiz.Position or Estado.centro
		local prox = clamp(1 - (alvo - base).Magnitude / (CONFIG.Raio * 1.4), 0, 1)
		adicionarShake(0.5 + prox * 1.6)
		flashDeTela(CONFIG.Cor.Violeta, 0.10 + prox * 0.22, 0.35)
		if prox > 0.55 then pulsoDeGlitch(inteiro(3, 7), 0.1) end

		tocarSom(SFX.Impacto, 0.25 + prox * 0.4, aleatorio(0.6, 1.1), false, 4)
	end)
end

--------------------------------------------------------------------------------
-- 11.4 . Relâmpago escuro atravessando o céu
--------------------------------------------------------------------------------
local function raioNoCeu()
	local altura = Estado.chaoY + aleatorio(220, 420)
	local ang    = aleatorio(0, math.pi * 2)
	local comp   = aleatorio(260, 520)

	local inicio = Vector3.new(
		Estado.centro.X + math.cos(ang) * comp * 0.5,
		altura,
		Estado.centro.Z + math.sin(ang) * comp * 0.5
	)
	local fim = Vector3.new(
		Estado.centro.X - math.cos(ang) * comp * 0.5,
		altura + aleatorio(-60, 60),
		Estado.centro.Z - math.sin(ang) * comp * 0.5
	)

	local segmentos = inteiro(7, 12)
	local anterior  = inicio
	local partes    = {}

	for s = 1, segmentos do
		local prog  = s / segmentos
		local ideal = inicio:Lerp(fim, prog)
		-- Deslocamento aleatório = forma de raio (não uma linha reta)
		local ponto = ideal + Vector3.new(aleatorio(-34, 34), aleatorio(-26, 26), aleatorio(-34, 34))
		if s == segmentos then ponto = fim end

		local delta = ponto - anterior
		if delta.Magnitude > 0.5 then
			local seg = novaParte({
				Shape        = Enum.PartType.Cylinder,
				Size         = Vector3.new(delta.Magnitude, aleatorio(1.2, 3.4), aleatorio(1.2, 3.4)),
				CFrame       = CFrame.lookAt(anterior + delta * 0.5, ponto) * CFrame.Angles(0, math.rad(90), 0),
				Color        = CONFIG.Cor.Vazio,
				Material     = Enum.Material.Neon,
				Transparency = 0,
			})
			local brilho = novaParte({
				Shape        = Enum.PartType.Cylinder,
				Size         = seg.Size * Vector3.new(1, 2.6, 2.6),
				CFrame       = seg.CFrame,
				Color        = CONFIG.Cor.Violeta,
				Material     = Enum.Material.Neon,
				Transparency = 0.55,
			})
			table.insert(partes, seg)
			table.insert(partes, brilho)
		end
		anterior = ponto
	end

	-- Piscar rápido e desaparecer
	task.spawn(function()
		for _ = 1, inteiro(2, 4) do
			for _, p in ipairs(partes) do
				if p.Parent then p.Transparency = aleatorio(0, 0.3) end
			end
			task.wait(aleatorio(0.02, 0.06))
			for _, p in ipairs(partes) do
				if p.Parent then p.Transparency = aleatorio(0.7, 1) end
			end
			task.wait(aleatorio(0.02, 0.05))
		end
		for _, p in ipairs(partes) do
			if p.Parent then
				animar(p, EASE.Saida(0.35), { Transparency = 1 })
				destruirApos(p, 0.45)
			end
		end
	end)

	adicionarShake(0.25)
end

--------------------------------------------------------------------------------
-- 11.5 . Orquestração do ataque
--------------------------------------------------------------------------------
local function faseAtaque(duracao)
	local corrompidos = {}

	-- O olho "carrega" antes de disparar
	if Olho then
		animar(Olho.iris, EASE.Suave(0.8), { Color = Color3.fromRGB(255, 120, 255) }, true)
		if Olho.energia then Olho.energia:Emit(60) end
	end

	animar(Post.cc, EASE.Suave(1.5), {
		Contrast   = 0.85,
		Brightness = -0.14,
		TintColor  = Color3.fromRGB(190, 150, 255),
	}, true)

	------------------------------------------------------------------
	-- Ondas de feixes: dezenas de impactos ao longo da fase
	------------------------------------------------------------------
	task.spawn(function()
		local t0 = os.clock()
		while Estado.ativo and (os.clock() - t0) < duracao do
			for _ = 1, CONFIG.FeixesPorOnda do
				local base = Estado.raiz and Estado.raiz.Position or Estado.centro
				-- Nunca exatamente em cima do jogador: preserva a leitura visual
				local alvo = pontoNoDisco(base, 12, CONFIG.Raio * 1.15)
				dispararFeixe(alvo, corrompidos)
				task.wait(aleatorio(0.04, 0.14))
			end
			task.wait(CONFIG.IntervaloOnda * aleatorio(0.7, 1.3))
		end
	end)

	------------------------------------------------------------------
	-- Relâmpagos escuros contínuos
	------------------------------------------------------------------
	task.spawn(function()
		local t0 = os.clock()
		while Estado.ativo and (os.clock() - t0) < duracao + 1 do
			raioNoCeu()
			task.wait(aleatorio(CONFIG.RaiosCeu * 0.4, CONFIG.RaiosCeu * 1.3))
		end
	end)

	------------------------------------------------------------------
	-- Pulso rítmico de FOV (sensação de coração acelerado)
	------------------------------------------------------------------
	task.spawn(function()
		local baseFOV = Camera.FieldOfView
		local t0 = os.clock()
		while Estado.ativo and (os.clock() - t0) < duracao do
			animar(Camera, EASE.Suave(0.55), { FieldOfView = baseFOV + 5 })
			task.wait(0.55)
			animar(Camera, EASE.Suave(0.75), { FieldOfView = baseFOV })
			task.wait(0.75)
		end
	end)

	return corrompidos
end

--==============================================================================
-- 12 . FASE 5 — ENCERRAMENTO
--      Tudo colapsa, a realidade cicatriza e o mundo volta ao normal.
--==============================================================================

local function faseEncerramento(duracao, refs)
	tocarSom(SFX.Rasgo, 0.5, 0.5, false, 6)

	------------------------------------------------------------------
	-- 12.1 . O olho fecha-se lentamente
	------------------------------------------------------------------
	if refs.olho and refs.olho.abertura then
		animar(refs.olho.abertura, EASE.Sine(duracao * 0.55), { Value = 0 }, true)
		if refs.olho.energia then refs.olho.energia:Emit(50) end
	end

	------------------------------------------------------------------
	-- 12.2 . Portais colapsam / mãos desaparecem em fumaça
	------------------------------------------------------------------
	if refs.portais then
		for _, item in ipairs(refs.portais) do
			if item.buraco then
				-- É um portal: implode
				animar(item.buraco, EASE.Entrada(duracao * 0.35), { Size = Vector3.new(0.4, 0, 0) }, true)
				animar(item.anel,   EASE.Entrada(duracao * 0.40), { Size = Vector3.new(0.25, 0, 0), Transparency = 1 }, true)
			elseif item.driver then
				-- É uma mão: mergulha de volta e evapora
				animar(item.driver, EASE.Entrada(duracao * 0.4), { Value = 0 }, true)
				if item.modelo then
					for _, p in ipairs(item.modelo:GetChildren()) do
						if p:IsA("BasePart") then
							local att = Instance.new("Attachment")
							att.Parent = p
							local fumo = Instance.new("ParticleEmitter")
							fumo.Texture        = CONFIG.Textura.Fumaca
							fumo.Color          = ColorSequence.new(CONFIG.Cor.Roxo, CONFIG.Cor.Vazio)
							fumo.Size           = NumberSequence.new(p.Size.Magnitude * 0.9, p.Size.Magnitude * 2)
							fumo.Transparency   = NumberSequence.new(0.35, 1)
							fumo.Lifetime       = NumberRange.new(0.8, 1.8)
							fumo.Rate           = 0
							fumo.Speed          = NumberRange.new(2, 9)
							fumo.SpreadAngle    = Vector2.new(180, 180)
							fumo.LightEmission  = 0.3
							fumo.LightInfluence = 0
							fumo.Parent         = att
							fumo:Emit(10)
						end
					end
				end
			end
		end
	end

	------------------------------------------------------------------
	-- 12.3 . Tentáculos recolhem para o céu
	------------------------------------------------------------------
	if refs.tentaculos then
		for _, tent in ipairs(refs.tentaculos) do
			animar(tent.driver, EASE.Sine(duracao * 0.5), { Value = 0 }, true)
		end
	end

	------------------------------------------------------------------
	-- 12.4 . Cubos negros e corrupção viram poeira
	------------------------------------------------------------------
	local function desfazerEmPoeira(parte, atraso)
		task.delay(atraso, function()
			if not (parte and parte.Parent and parte:IsA("BasePart")) then return end

			local att = Instance.new("Attachment")
			att.Parent = parte
			local poeira = Instance.new("ParticleEmitter")
			poeira.Texture        = CONFIG.Textura.Fumaca
			poeira.Color          = ColorSequence.new(CONFIG.Cor.Vazio, CONFIG.Cor.Roxo)
			poeira.Size           = NumberSequence.new(parte.Size.Magnitude * 0.4, parte.Size.Magnitude * 1.2)
			poeira.Transparency   = NumberSequence.new(0.3, 1)
			poeira.Lifetime       = NumberRange.new(0.8, 2.0)
			poeira.Rate           = 0
			poeira.Speed          = NumberRange.new(3, 14)
			poeira.SpreadAngle    = Vector2.new(180, 180)
			poeira.Acceleration   = Vector3.new(0, -6, 0)
			poeira.LightEmission  = 0.4
			poeira.LightInfluence = 0
			poeira.Parent         = att
			poeira:Emit(inteiro(8, 18))

			animar(parte, EASE.Suave(0.9), {
				Size         = parte.Size * 0.05,
				Transparency = 1,
			})
		end)
	end

	local todos = {}
	for _, lista in ipairs({ refs.corrupcao or {}, refs.corrompidos or {} }) do
		for _, p in ipairs(lista) do
			table.insert(todos, p)
		end
	end
	for i, parte in ipairs(todos) do
		desfazerEmPoeira(parte, (i / math.max(#todos, 1)) * duracao * 0.5)
	end

	------------------------------------------------------------------
	-- 12.5 . As rachaduras no espaço fecham-se
	------------------------------------------------------------------
	if refs.rachaduras then
		local total = math.max(#refs.rachaduras, 1)
		for i, linha in ipairs(refs.rachaduras) do
			task.delay((i / total) * duracao * 0.45, function()
				if linha and linha.Parent then
					animar(linha, EASE.Entrada(0.9), {
						Size         = Vector3.new(linha.Size.X, linha.Size.Y, 0),
						Transparency = 1,
					})
				end
			end)
		end
	end

	------------------------------------------------------------------
	-- 12.6 . Pós-processamento e iluminação regressam ao normal
	------------------------------------------------------------------
	local infoRetorno = TweenInfo.new(duracao * 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

	animar(Post.cc,    infoRetorno, { Saturation = 0, Contrast = 0, Brightness = 0, TintColor = Color3.new(1, 1, 1) }, true)
	animar(Post.bloom, infoRetorno, { Intensity = 0, Size = 24, Threshold = 2 }, true)
	animar(Post.blur,  infoRetorno, { Size = 0 }, true)
	animar(Post.sun,   infoRetorno, { Intensity = 0 }, true)
	animar(Post.dof,   infoRetorno, { FarIntensity = 0, NearIntensity = 0, InFocusRadius = 100 }, true)

	animar(UI.escuro, infoRetorno, { BackgroundTransparency = 1 }, true)
	for _, faixa in ipairs(UI.vinheta) do
		animar(faixa, infoRetorno, { BackgroundTransparency = 1 }, true)
	end

	-- A intensidade global cai suavemente: o pulso devolve o brilho ao mundo
	local queda = driver(1, 0, infoRetorno)
	local fn = addUpdater(function()
		Estado.intensidade = clamp(queda.Value, 0, 1)
	end)
	Estado.registry:Add(function() removeUpdater(fn) end)

	------------------------------------------------------------------
	-- 12.7 . Último suspiro: onda que "cicatriza" a área
	------------------------------------------------------------------
	task.delay(duracao * 0.35, function()
		if not Estado.ativo then return end
		local onda = novaParte({
			Shape        = Enum.PartType.Cylinder,
			Size         = Vector3.new(0.5, 4, 4),
			CFrame       = CFrame.new(Estado.centro.X, Estado.chaoY + 1, Estado.centro.Z) * CFrame.Angles(0, 0, math.rad(90)),
			Color        = CONFIG.Cor.Brilho,
			Material     = Enum.Material.Neon,
			Transparency = 0.3,
		})
		animar(onda, EASE.Explosao(1.6), {
			Size         = Vector3.new(0.2, CONFIG.Raio * 2.6, CONFIG.Raio * 2.6),
			Transparency = 1,
		})
		destruirApos(onda, 1.8)
		flashDeTela(CONFIG.Cor.Brilho, 0.25, 1.2)
		adicionarShake(0.5)
	end)

	task.wait(duracao)
end

--==============================================================================
-- 13 . ORQUESTRAÇÃO DA SEQUÊNCIA E LIMPEZA
--==============================================================================

--------------------------------------------------------------------------------
-- 13.1 . Loop mestre: um único RenderStepped faz avançar o relógio e executa
--        todos os updaters. Se um updater falhar, é removido em vez de
--        partir a sequência inteira.
--------------------------------------------------------------------------------
local function iniciarLoopMestre()
	local conn = RunService.RenderStepped:Connect(function(dt)
		Estado.relogio = Estado.relogio + dt

		-- Mantém a referência da raiz do personagem sempre fresca
		local char = LocalPlayer.Character
		if char then
			Estado.raiz = char:FindFirstChild("HumanoidRootPart")
		end

		for fn in pairs(Updaters) do
			local ok, erro = pcall(fn, dt)
			if not ok then
				Updaters[fn] = nil
				warn("[InvasaoDoVazio] updater removido após erro: " .. tostring(erro))
			end
		end
	end)
	Estado.registry:Add(conn)
end

--------------------------------------------------------------------------------
-- 13.2 . Limpeza total — nada fica para trás
--------------------------------------------------------------------------------
local function limparTudo()
	Estado.ativo = false

	-- Remove todos os updaters remanescentes
	for fn in pairs(Updaters) do
		Updaters[fn] = nil
	end

	-- Desfaz conexões, tweens, efeitos de pós-processamento e restaurações
	if Estado.registry then
		Estado.registry:Limpar()
		Estado.registry = nil
	end

	-- Destrói a pasta 3D inteira (garante que NENHUM objeto sobrevive)
	if Estado.pasta and Estado.pasta.Parent then
		Estado.pasta:Destroy()
	end
	Estado.pasta = nil

	Olho = nil
	UI   = {}
	Post = {}
	Estado.shake       = 0
	Estado.intensidade = 0
	Estado.relogio     = 0
end

--------------------------------------------------------------------------------
-- 13.3 . A sequência completa
--------------------------------------------------------------------------------
local function executarInvasao()
	----------------------------------------------------------------
	-- Guardas de segurança
	----------------------------------------------------------------
	local char = LocalPlayer.Character
	local raiz = char and char:FindFirstChild("HumanoidRootPart")
	if not raiz then return end

	----------------------------------------------------------------
	-- Preparação do estado
	----------------------------------------------------------------
	Estado.ativo       = true
	Estado.registry    = Registry.novo()
	Estado.pasta       = criarPasta()
	Estado.raiz        = raiz
	Estado.centro      = raiz.Position
	Estado.chaoY       = alturaDoSolo(raiz.Position)
	Estado.relogio     = 0
	Estado.intensidade = 0
	Camera             = Workspace.CurrentCamera

	-- Se o jogador morrer a meio, encerramos com elegância
	local humanoide = char:FindFirstChildOfClass("Humanoid")
	if humanoide then
		Estado.registry:Add(humanoide.Died:Connect(function()
			Estado.ativo = false
		end))
	end

	----------------------------------------------------------------
	-- Infraestrutura
	----------------------------------------------------------------
	criarCamadaDeTela()
	criarPosProcessamento()
	iniciarLoopMestre()
	iniciarCamera()
	iniciarPulsoDeIluminacao()
	iniciarAberracaoCromatica()

	-- A intensidade sobe de 0 a 1 durante o início: é o "volume" do Vazio
	local subida = driver(0, 1, EASE.Suave(CONFIG.Duracao.Inicio))
	local fnIntensidade = addUpdater(function()
		Estado.intensidade = math.max(Estado.intensidade, clamp(subida.Value, 0, 1))
	end)
	Estado.registry:Add(function() removeUpdater(fnIntensidade) end)

	----------------------------------------------------------------
	-- Execução faseada
	----------------------------------------------------------------
	local refs = {}

	-- FASE 1 — INÍCIO --------------------------------------------
	refs.rachaduras = faseInicio(CONFIG.Duracao.Inicio)
	task.wait(CONFIG.Duracao.Inicio)
	if not Estado.ativo then limparTudo() return end

	-- FASE 2 — CORRUPÇÃO -----------------------------------------
	refs.corrupcao = faseCorrupcao(CONFIG.Duracao.Corrupcao)
	task.wait(CONFIG.Duracao.Corrupcao)
	if not Estado.ativo then limparTudo() return end

	-- FASE 3 — MANIFESTAÇÃO --------------------------------------
	local manifest  = faseManifestacao(CONFIG.Duracao.Manifestacao)
	refs.olho       = manifest.olho
	refs.tentaculos = manifest.tentaculos
	task.wait(CONFIG.Duracao.Manifestacao)
	refs.portais = manifest.portaisRef()
	if not Estado.ativo then limparTudo() return end

	-- FASE 4 — ATAQUE --------------------------------------------
	refs.corrompidos = faseAtaque(CONFIG.Duracao.Ataque)
	task.wait(CONFIG.Duracao.Ataque)
	if not Estado.ativo then limparTudo() return end

	-- FASE 5 — ENCERRAMENTO --------------------------------------
	faseEncerramento(CONFIG.Duracao.Encerramento, refs)

	----------------------------------------------------------------
	-- Limpeza final
	----------------------------------------------------------------
	limparTudo()
end

--------------------------------------------------------------------------------
-- 13.4 . Ponto de entrada seguro: um erro nunca deixa o mundo preso no
--        estado corrompido.
--------------------------------------------------------------------------------
local function ativarHabilidade()
	if Estado.ativo or Estado.emCooldown then return end
	Estado.emCooldown = true

	task.spawn(function()
		local ok, erro = pcall(executarInvasao)
		if not ok then
			warn("[InvasaoDoVazio] erro na sequência: " .. tostring(erro))
			pcall(limparTudo)
		end

		task.delay(CONFIG.Cooldown, function()
			Estado.emCooldown = false
		end)
	end)
end

--==============================================================================
-- 14 . ENTRADA DO JOGADOR (PC + MOBILE)
--==============================================================================

-- Teclado: tecla Q (ignora quando o jogador está a escrever no chat)
Estado.conexaoInput = UserInputService.InputBegan:Connect(function(input, processadoPelaGUI)
	if processadoPelaGUI then return end
	if input.KeyCode == CONFIG.Tecla then
		ativarHabilidade()
	end
end)

-- Toque: botão na tela (criado apenas em dispositivos táteis)
criarBotaoMobile(ativarHabilidade)

-- Segurança extra: ao respawnar, limpamos qualquer resíduo de uma execução
-- anterior e atualizamos a referência da câmera.
LocalPlayer.CharacterAdded:Connect(function()
	Camera = Workspace.CurrentCamera
	if Estado.ativo then
		Estado.ativo = false
		task.delay(0.2, limparTudo)
	end
end)

print("[Invasão do Vazio] pronta. Pressione Q (PC) ou use o botão (mobile).")
