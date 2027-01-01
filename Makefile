# make test            run all Lua unit tests in tests/
# make test TESTS=...  run only the given test files
# make characters      convert KayKit characters and clips to GLB
# make props           convert KayKit props to GLB
# make roads           cut KayKit road tiles into pieces for the grid
#                      (BLENDER=path/to/blender if it isn't on PATH)
#
# Tests run with the LuaJIT inside bob.jar (the same Lua as the engine),
# extracted into tools/bob/ on first use.

BOB_JAR := $(lastword $(sort $(wildcard tools/bob/bob-*.jar)))

UNAME := $(shell uname -s)-$(shell uname -m)
PLATFORM_Darwin-arm64 := arm64-macos
PLATFORM_Darwin-x86_64 := x86_64-macos
PLATFORM_Linux-x86_64 := x86_64-linux
PLATFORM_Linux-aarch64 := arm64-linux
PLATFORM := $(PLATFORM_$(UNAME))

LUAJIT := tools/bob/luajit-64-$(PLATFORM)
TESTS ?= $(wildcard tests/*_test.lua)

.PHONY: test
test: $(LUAJIT)
	$(LUAJIT) tests/run.lua $(TESTS)

$(LUAJIT): $(BOB_JAR)
	@test -n "$(PLATFORM)" || { echo "unsupported platform: $(UNAME)"; exit 1; }
	@test -n "$(BOB_JAR)" || { echo "no bob jar in tools/bob/"; exit 1; }
	unzip -o -q -j $(BOB_JAR) libexec/$(PLATFORM)/luajit-64 -d tools/bob
	mv tools/bob/luajit-64 $@
	chmod +x $@
	touch $@  # unzip keeps the old date in the jar

# Characters -------------------------------------------------------------

BLENDER ?= blender
FBX_TO_GLB = $(BLENDER) --background --factory-startup --python-exit-code 1 --python tools/fbx_to_glb.py --

# KayKit characters, scaled to about 1.8 m. All go on the skeleton of the clip
# files, so they share the clips. Textures stay separate PNGs too.
KAYKIT_CHARS := assets/KayKit_Characters
KAYKIT_CHARS_SCALE := 0.78
CHARS_OUT := Machi/assets/characters
CHARS_RIG := $(KAYKIT_CHARS)/animations/Rig_Medium_General.glb
CHARS_MOVES := $(KAYKIT_CHARS)/animations/Rig_Medium_MovementBasic.glb
CHARS_GLB := $(patsubst $(KAYKIT_CHARS)/%,$(CHARS_OUT)/%,$(wildcard $(KAYKIT_CHARS)/*.glb))
CHARS_CLIPS := $(patsubst %,$(CHARS_OUT)/animations/%.glb,idle walk run)
CHARS_TEX := $(patsubst $(KAYKIT_CHARS)/%,$(CHARS_OUT)/textures/%,$(wildcard $(KAYKIT_CHARS)/*.png))

.PHONY: characters
characters: $(CHARS_GLB) $(CHARS_CLIPS) $(CHARS_TEX)

# Each character's texture. It's also embedded, so Defold's glTF material
# samples a base color texture at all (it only does when the GLB has one).
$(CHARS_OUT)/Farmer_B.glb: TEXTURE := farmer_texture_A
$(CHARS_OUT)/Hiker.glb: TEXTURE := hiker_texture
$(CHARS_OUT)/Protagonist_A.glb: TEXTURE := protagonist_texture
$(CHARS_OUT)/Protagonist_B.glb: TEXTURE := protagonist_texture
$(CHARS_OUT)/Survivalist.glb: TEXTURE := survivalist_texture
$(CHARS_OUT)/Werewolf_Man.glb: TEXTURE := werewolf_A
# The lenses of the glasses are see-through, which needs a second material.
$(CHARS_OUT)/Protagonist_A.glb: CHAR_FLAGS := --drop-material glass

$(CHARS_OUT)/%.glb: $(KAYKIT_CHARS)/%.glb $(CHARS_RIG) tools/fbx_to_glb.py
	@test -n "$(TEXTURE)" || { echo "set TEXTURE for $@ in the Makefile"; exit 1; }
	@mkdir -p $(@D)
	@echo "convert $(<F)"
	@$(FBX_TO_GLB) $< $@ --zup --scale $(KAYKIT_CHARS_SCALE) --join \
		--skeleton $(CHARS_RIG) --material-name M_COSTUME $(CHAR_FLAGS) \
		--texture $(KAYKIT_CHARS)/$(TEXTURE).png > $@.log 2>&1 \
		|| { cat $@.log; rm -f $@ $@.log; exit 1; }
	@rm -f $@.log

$(CHARS_OUT)/animations/idle.glb: CLIP := Idle_A
$(CHARS_OUT)/animations/idle.glb: CLIP_FILE := $(CHARS_RIG)
$(CHARS_OUT)/animations/walk.glb: CLIP := Walking_B
$(CHARS_OUT)/animations/walk.glb: CLIP_FILE := $(CHARS_MOVES)
$(CHARS_OUT)/animations/run.glb: CLIP := Running_A
$(CHARS_OUT)/animations/run.glb: CLIP_FILE := $(CHARS_MOVES)

$(CHARS_CLIPS): $(CHARS_RIG) $(CHARS_MOVES) tools/fbx_to_glb.py
	@mkdir -p $(@D)
	@echo "convert the clip $(CLIP)"
	@$(FBX_TO_GLB) $(CLIP_FILE) $@ --zup --scale $(KAYKIT_CHARS_SCALE) \
		--skeleton $(CHARS_RIG) --clip $(CLIP) > $@.log 2>&1 \
		|| { cat $@.log; rm -f $@ $@.log; exit 1; }
	@rm -f $@.log

$(CHARS_OUT)/textures/%.png: $(KAYKIT_CHARS)/%.png
	@mkdir -p $(@D)
	cp $< $@

# Props ------------------------------------------------------------------

# KayKit City Builder Bits: miniature, so scaled to meters. They share one
# texture, which stays a separate PNG.
KAYKIT_CITY := assets/KayKit_City_Builder_Bits_1.0/gltf
KAYKIT_CITY_SCALE := 4.5
PROPS_OUT := Machi/assets/props/kaykit_city
PROPS_GLB := $(patsubst $(KAYKIT_CITY)/%.gltf,$(PROPS_OUT)/%.glb,$(subst _withoutBase,,\
	$(filter-out $(KAYKIT_CITY)/road_%,$(wildcard $(KAYKIT_CITY)/*.gltf))))

.PHONY: props
props: $(PROPS_GLB) $(PROPS_OUT)/citybits_texture.png

define CONVERT_PROP
	@mkdir -p $(@D)
	@echo "convert $(<F)"
	@$(FBX_TO_GLB) $< $@ --zup --scale $(KAYKIT_CITY_SCALE) --join \
		--material-name M_PROP > $@.log 2>&1 \
		|| { cat $@.log; rm -f $@ $@.log; exit 1; }
	@rm -f $@.log
endef

# Buildings come without their square of pavement. This rule must stay first.
$(PROPS_OUT)/building_%.glb: $(KAYKIT_CITY)/building_%_withoutBase.gltf \
		$(KAYKIT_CITY)/building_%_withoutBase.bin tools/fbx_to_glb.py
	$(CONVERT_PROP)

$(PROPS_OUT)/%.glb: $(KAYKIT_CITY)/%.gltf $(KAYKIT_CITY)/%.bin tools/fbx_to_glb.py
	$(CONVERT_PROP)

$(PROPS_OUT)/citybits_texture.png: $(KAYKIT_CITY)/citybits_texture.png
	@mkdir -p $(@D)
	cp $< $@

# Roads ------------------------------------------------------------------

# Road tiles cut into quarters (levels/blocks/roads.lua). The first two of 4
# are enough for tiles that look the same turned by 180 degrees.
ROADS_OUT := Machi/levels/blocks/pieces
ROADS_HALF := road_straight road_straight_crossing road_junction
ROADS_WHOLE := road_corner_curved road_tsplit
ROADS_GLB := $(patsubst %,$(ROADS_OUT)/%_0.glb,$(ROADS_HALF) $(ROADS_WHOLE))

.PHONY: roads
roads: $(ROADS_GLB) $(PROPS_OUT)/citybits_texture.png

# Makes the tile's other pieces too.
$(ROADS_OUT)/road_%_0.glb: $(KAYKIT_CITY)/road_%.gltf $(KAYKIT_CITY)/road_%.bin \
		tools/make_road_pieces.py
	@echo "cut $(<F)"
	@$(BLENDER) --background --factory-startup --python-exit-code 1 \
		--python tools/make_road_pieces.py -- $< $(@D) \
		$(if $(filter road_$*,$(ROADS_HALF)),2,4) > $@.log 2>&1 \
		|| { cat $@.log; rm -f $@ $@.log; exit 1; }
	@rm -f $@.log
