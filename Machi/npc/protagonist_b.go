components {
  id: "npc"
  component: "/npc/npc.script"
}
embedded_components {
  id: "model"
  type: "model"
  data: "mesh: \"/assets/characters/Protagonist_B.glb\"\n"
  "skeleton: \"/assets/characters/Protagonist_B.glb\"\n"
  "animations: \"/assets/characters/character.animationset\"\n"
  "default_animation: \"idle\"\n"
  "name: \"{{NAME}}\"\n"
  "materials {\n"
  "  name: \"M_COSTUME\"\n"
  "  material: \"/builtins/materials/gltf_skinned.material\"\n"
  "  textures {\n"
  "    sampler: \"PbrMetallicRoughness_baseColorTexture\"\n"
  "    texture: \"/assets/characters/textures/protagonist_texture.png\"\n"
  "  }\n"
  "}\n"
  "mesh_name: \"Mesh\"\n"
  "mesh_index: 0\n"
  ""
}
