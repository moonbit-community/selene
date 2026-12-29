///|
fn resolve_scene_skin_bindings(
  template : SceneTemplate,
  node_entities : Array[@ecs.Entity?],
  pending_skin_bindings : Array[PendingSkinBinding],
) -> Unit {
  for pending in pending_skin_bindings {
    guard pending.skin_index >= 0 &&
      pending.skin_index < template.skins.length() else {
      continue
    }
    let skin = template.skins[pending.skin_index]
    let joint_entities : Array[@ecs.Entity] = []
    let mut complete = true
    for joint_node_index in skin.joints {
      guard node_entities.get(joint_node_index).unwrap_or(None)
        is Some(joint_entity) else {
        complete = false
        break
      }
      joint_entities.push(joint_entity)
    }
    if joint_entities.length() == 0 || !complete {
      continue
    }
    @animation.bind_skinned_mesh(pending.entity, {
      target_entity: pending.target_entity,
      mesh: pending.mesh,
      base_positions: pending.skinned.base_positions,
      indices: pending.skinned.indices,
      topology: pending.skinned.topology,
      base_normals: pending.skinned.base_normals,
      uv_sets: pending.skinned.uv_sets,
      colors: pending.skinned.colors,
      tangents: pending.skinned.tangents,
      morph_targets: to_animation_morph_targets(pending.skinned.morph_targets),
      morph_weights: resolve_morph_weights(
        pending.skinned.morph_targets.length(),
        pending.skinned.morph_weights,
      ),
      influences: pending.skinned.influences,
      joint_entities,
      inverse_bind_matrices: skin.inverse_bind_matrices,
    })
  }
}

///|
fn clone_mesh_handle(handle : @render3d.MeshHandle) -> @render3d.MeshHandle {
  match @render3d.mesh_asset(handle) {
    Some(mesh_asset) => @render3d.register_mesh_asset(mesh_asset)
    None => handle
  }
}

///|
fn to_animation_morph_targets(
  targets : Array[MorphTargetTemplate],
) -> Array[@animation.MorphTargetBinding3D] {
  let output : Array[@animation.MorphTargetBinding3D] = []
  for target in targets {
    output.push({
      position_deltas: target.position_deltas,
      normal_deltas: target.normal_deltas,
    })
  }
  output
}

///|
fn bind_instantiated_morph_mesh(
  entity : @ecs.Entity,
  target_entity : @ecs.Entity,
  mesh : @render3d.MeshHandle,
  binding : SkinnedPrimitiveTemplate,
  morph_weights : Array[Double],
) -> Unit {
  let world = @ecs.require_current_world()
  @ecs.commands(world).add(_ => {
    guard entity.is_valid_in(world) else { return }
    @animation.bind_morph_mesh(entity, {
      target_entity,
      mesh,
      base_positions: binding.base_positions,
      indices: binding.indices,
      topology: binding.topology,
      base_normals: binding.base_normals,
      uv_sets: binding.uv_sets,
      colors: binding.colors,
      tangents: binding.tangents,
      morph_targets: to_animation_morph_targets(binding.morph_targets),
      morph_weights: resolve_morph_weights(
        binding.morph_targets.length(),
        morph_weights,
      ),
    })
  })
}

///|
fn instantiate_scene_node(
  template : SceneTemplate,
  node_index : Int32,
  parent : @ecs.Entity,
  root_entity : @ecs.Entity,
  node_entities : Array[@ecs.Entity?],
  pending_skin_bindings : Array[PendingSkinBinding],
  parts : Map[String, @ecs.Entity],
  parent_path : String,
  depth : Int32,
) -> Unit {
  if depth > 512 {
    return
  }
  guard node_index >= 0 && node_index < template.nodes.length() else { return }
  let node = template.nodes[node_index]
  let world = @ecs.require_current_world()
  let draft = @ecs.commands(world).draft()
  let base_name = node.name.unwrap_or("node\{node_index}")
  let path_base = "\{parent_path}/\{base_name}"
  let entity_name = if parts.contains(path_base) {
    "\{base_name}#\{node_index}"
  } else {
    base_name
  }
  let entity_path = if parts.contains(path_base) {
    "\{parent_path}/\{entity_name}"
  } else {
    path_base
  }
  draft.add(@name.Name(entity_name))
  draft.add(@animation.AnimationTargetId(entity_path))
  draft.add(@animation.AnimatedBy(root_entity))
  draft.add(@transform.Spatial(node.transform))
  if node.camera is Some(camera) {
    draft.add(camera)
  }
  if node.directional_light is Some(light) {
    draft.add(light)
  }
  if node.point_light is Some(light) {
    draft.add(light)
  }
  if node.spot_light is Some(light) {
    draft.add(light)
  }
  let single_renderer = if node.renderers.length() == 1 {
    let template_renderer = node.renderers[0]
    let renderer = match template_renderer.skinned {
      Some(_) =>
        {
          ..template_renderer.renderer,
          mesh: clone_mesh_handle(template_renderer.renderer.mesh),
        }
      None => template_renderer.renderer
    }
    draft.add(renderer)
    Some((renderer, template_renderer.skinned))
  } else {
    None
  }
  let entity = @ecs.commands(world).spawn_draft(draft, parent~)
  parts.set(entity_path, entity)
  node_entities[node_index] = Some(entity)
  if single_renderer is Some((renderer, skinned)) {
    if skinned is Some(_) {
      @ecs.commands(world).add(_ => {
        if !entity.is_valid_in(world) {
          @render3d.release_mesh_asset(renderer.mesh)
        }
      })
    }
    if node.skin_index is Some(skin_index) &&
      skinned is Some(skinned) &&
      skinned.influences.length() > 0 {
      pending_skin_bindings.push({
        entity,
        target_entity: entity,
        mesh: renderer.mesh,
        skin_index,
        skinned: { ..skinned, morph_weights: node.morph_weights.copy(), },
      })
    } else if skinned is Some(skinned) && skinned.morph_targets.length() > 0 {
      bind_instantiated_morph_mesh(
        entity,
        entity,
        renderer.mesh,
        skinned,
        node.morph_weights,
      )
    }
  } else if node.renderers.length() > 1 {
    for primitive_index, template_renderer in node.renderers {
      let renderer = match template_renderer.skinned {
        Some(_) =>
          {
            ..template_renderer.renderer,
            mesh: clone_mesh_handle(template_renderer.renderer.mesh),
          }
        None => template_renderer.renderer
      }
      let primitive_entity = @ecs.commands(world).spawn(
        (@transform.Spatial(@transform.Transform::identity()), renderer),
        parent=entity,
      )
      parts.set("\{entity_path}/primitive\{primitive_index}", primitive_entity)
      if template_renderer.skinned is Some(_) {
        @ecs.commands(world).add(_ => {
          if !primitive_entity.is_valid_in(world) {
            @render3d.release_mesh_asset(renderer.mesh)
          }
        })
      }
      if node.skin_index is Some(skin_index) &&
        template_renderer.skinned is Some(skinned) &&
        skinned.influences.length() > 0 {
        pending_skin_bindings.push({
          entity: primitive_entity,
          target_entity: entity,
          mesh: renderer.mesh,
          skin_index,
          skinned: { ..skinned, morph_weights: node.morph_weights.copy(), },
        })
      } else if template_renderer.skinned is Some(skinned) &&
        skinned.morph_targets.length() > 0 {
        bind_instantiated_morph_mesh(
          primitive_entity,
          entity,
          renderer.mesh,
          skinned,
          node.morph_weights,
        )
      }
    }
  }
  for child_index in node.children {
    instantiate_scene_node(
      template,
      child_index,
      entity,
      root_entity,
      node_entities,
      pending_skin_bindings,
      parts,
      entity_path,
      depth + 1,
    )
  }
}

///|
const GLB_MAGIC_G : Int32 = 103

///|
const GLB_MAGIC_L : Int32 = 108

///|
const GLB_MAGIC_T : Int32 = 84

///|
const GLB_MAGIC_F : Int32 = 70

///|
const GLB_CHUNK_TYPE_JSON : Int32 = 1313821514

///|
const GLB_CHUNK_TYPE_BIN : Int32 = 5130562

///|
let reported_scene_load_failures : Set[String] = Set([])

///|
fn report_scene_load_failure(path : String, message : String) -> Unit {
  let key = path + ":" + message
  if reported_scene_load_failures.contains(key) {
    return
  }
  reported_scene_load_failures.insert(key)
  println("[selene][scene3d-error] \{message}: \{path}")
}

///|
fn glb_magic_matches(bytes : Bytes) -> Bool {
  bytes.length() >= 4 &&
  bytes[0].to_int() == GLB_MAGIC_G &&
  bytes[1].to_int() == GLB_MAGIC_L &&
  bytes[2].to_int() == GLB_MAGIC_T &&
  bytes[3].to_int() == GLB_MAGIC_F
}

///|
fn parse_glb_source(bytes : Bytes) -> GltfSource? {
  if bytes.length() < 20 {
    return None
  }
  guard read_u32_le(bytes, 4) is Some(version) && version == 2 else {
    return None
  }
  guard read_u32_le(bytes, 8) is Some(total_length) &&
    total_length <= bytes.length() else {
    return None
  }
  let mut offset = 12
  let mut json_document : Json? = None
  let glb_buffers : Array[Bytes?] = []
  while offset + 8 <= total_length {
    guard read_u32_le(bytes, offset) is Some(chunk_length) else { return None }
    guard read_u32_le(bytes, offset + 4) is Some(chunk_type) else {
      return None
    }
    let chunk_start = offset + 8
    let chunk_end = chunk_start + chunk_length
    if chunk_end > total_length || chunk_end > bytes.length() {
      return None
    }
    let chunk_bytes = bytes[chunk_start:chunk_end].to_owned()
    match chunk_type {
      GLB_CHUNK_TYPE_JSON =>
        if json_document is None {
          let chunk_text = @utf8.decode(chunk_bytes) catch { _ => return None }
          let document = @json.parse(chunk_text) catch { _ => return None }
          json_document = Some(document)
        }
      GLB_CHUNK_TYPE_BIN => glb_buffers.push(Some(chunk_bytes))
      _ => ()
    }
    offset = chunk_end
  }
  match json_document {
    Some(document) => Some({ document, glb_buffers, })
    None => None
  }
}

///|
fn load_scene_template(path : String) -> SceneTemplate {
  guard @asset.read_bytes(path) is Some(bytes) else {
    report_scene_load_failure(path, "Scene asset could not be read")
    return SceneTemplate()
  }
  match parse_gltf_source(bytes) {
    Some(source) => parse_scene_template(path, source)
    None => {
      report_scene_load_failure(path, "Scene asset is not valid glTF/GLB")
      SceneTemplate()
    }
  }
}

///|
fn parse_gltf_source(bytes : Bytes) -> GltfSource? {
  if glb_magic_matches(bytes) {
    return parse_glb_source(bytes)
  }
  let source = @utf8.decode(bytes) catch { _ => return None }
  let document = @json.parse(source) catch { _ => return None }
  Some({ document, glb_buffers: [], })
}

///|
fn parse_scene_template(path : String, source : GltfSource) -> SceneTemplate {
  guard json_object(source.document) is Some(root_object) else {
    return SceneTemplate()
  }
  let buffers = parse_buffer_blobs(path, root_object, source.glb_buffers)
  let buffer_views = parse_buffer_views(root_object)
  let accessors = parse_accessors(root_object)
  let image_handles = parse_image_handles(
    path, root_object, buffers, buffer_views,
  )
  let texture_sources = parse_texture_sources(root_object, image_handles)
  let material_handles = parse_material_handles(
    root_object, texture_sources, image_handles,
  )
  let skins = parse_skin_templates(
    root_object, buffers, buffer_views, accessors,
  )
  let cameras = parse_camera_templates(root_object)
  let lights = parse_light_templates(root_object)
  let mesh_templates = parse_mesh_templates(
    root_object, material_handles, buffers, buffer_views, accessors,
  )
  guard parse_node_templates(root_object, mesh_templates, cameras, lights)
    is Some(nodes) else {
    report_scene_load_failure(path, "Node matrix is not a finite TRS transform")
    return SceneTemplate()
  }
  let roots = parse_root_nodes(root_object, nodes.length())
  let animations = parse_animation_clips(
    root_object, buffers, buffer_views, accessors, nodes, roots,
  )
  { roots, nodes, skins, animations, }
}

///|
fn parse_skin_templates(
  root_object : Map[String, Json],
  buffers : Array[Bytes?],
  buffer_views : Array[BufferViewTemplate?],
  accessors : Array[AccessorTemplate?],
) -> Array[SkinTemplate] {
  guard root_object.get("skins") is Some(skins_json) else { return [] }
  guard json_array(skins_json) is Some(skins) else { return [] }
  let output : Array[SkinTemplate] = []
  for skin_json in skins {
    guard json_object(skin_json) is Some(skin_object) else {
      output.push({ joints: [], inverse_bind_matrices: [], })
      continue
    }
    let joints = match field_array(skin_object, "joints") {
      Some(joints_json) => {
        let values : Array[Int32] = []
        for value in joints_json {
          if json_int(value) is Some(index) {
            values.push(index)
          }
        }
        values
      }
      None => []
    }
    let inverse_bind_matrices = match
      field_int(skin_object, "inverseBindMatrices") {
      Some(accessor_index) =>
        read_accessor_mat4(accessor_index, buffers, buffer_views, accessors).unwrap_or([],
        )
      None => []
    }
    let matrices = inverse_bind_matrices.copy()
    while matrices.length() < joints.length() {
      matrices.push(@math.Mat4::identity())
    }
    output.push({ joints, inverse_bind_matrices: matrices, })
  }
  output
}

///|
fn assign_scene_node_target_ids(
  nodes : Array[SceneNodeTemplate],
  node_index : Int32,
  parent_path : String,
  seen_paths : Set[String],
  output : Map[Int32, @animation.AnimationTargetId],
  depth : Int32,
) -> Unit {
  if depth > 512 || node_index < 0 || node_index >= nodes.length() {
    return
  }
  let node = nodes[node_index]
  let base_name = node.name.unwrap_or("node\{node_index}")
  let path_base = "\{parent_path}/\{base_name}"
  let path = if seen_paths.contains(path_base) {
    "\{path_base}#\{node_index}"
  } else {
    path_base
  }
  seen_paths.insert(path)
  output.set(node_index, AnimationTargetId(path))
  for child_index in node.children {
    assign_scene_node_target_ids(
      nodes,
      child_index,
      path,
      seen_paths,
      output,
      depth + 1,
    )
  }
}

///|
fn compute_scene_node_target_ids(
  nodes : Array[SceneNodeTemplate],
  roots : Array[Int32],
) -> Map[Int32, @animation.AnimationTargetId] {
  let output : Map[Int32, @animation.AnimationTargetId] = Map([])
  let seen_paths : Set[String] = Set([])
  for root_order, node_index in roots {
    assign_scene_node_target_ids(
      nodes,
      node_index,
      "root\{root_order}",
      seen_paths,
      output,
      0,
    )
  }
  output
}

///|
fn parse_animation_clips(
  root_object : Map[String, Json],
  buffers : Array[Bytes?],
  buffer_views : Array[BufferViewTemplate?],
  accessors : Array[AccessorTemplate?],
  nodes : Array[SceneNodeTemplate],
  roots : Array[Int32],
) -> Map[String, @animation.AnimationClipHandle] {
  let animations : Map[String, @animation.AnimationClipHandle] = Map([])
  guard root_object.get("animations") is Some(animations_json) else {
    return animations
  }
  guard json_array(animations_json) is Some(animation_items) else {
    return animations
  }
  let target_ids = compute_scene_node_target_ids(nodes, roots)
  for animation_index, animation_json in animation_items {
    guard json_object(animation_json) is Some(animation_object) else {
      continue
    }
    let channels = parse_animation_channels(
      animation_object, buffers, buffer_views, accessors, target_ids,
    )
    if channels.length() == 0 {
      continue
    }
    let name = field_string(animation_object, "name").unwrap_or(
      "animation_\{animation_index}",
    )
    let clip = @animation.AnimationClip(name)
    for channel in channels {
      if channel.translations.length() > 0 {
        clip.add_curve_to_target(
          channel.target,
          @animation.VariableCurve::vec3(
            @animation.transform_translation_field(),
            channel.translations,
            interpolation=channel.interpolation,
          ),
        )
      }
      if channel.rotations.length() > 0 {
        clip.add_curve_to_target(
          channel.target,
          @animation.VariableCurve::quat(
            @animation.transform_rotation_field(),
            channel.rotations,
            interpolation=channel.interpolation,
          ),
        )
      }
      if channel.scales.length() > 0 {
        clip.add_curve_to_target(
          channel.target,
          @animation.VariableCurve::vec3(
            @animation.transform_scale_field(),
            channel.scales,
            interpolation=channel.interpolation,
          ),
        )
      }
      if channel.weights.length() > 0 {
        clip.add_curve_to_target(
          channel.target,
          @animation.VariableCurve::weights(
            @animation.morph_weights_field(),
            channel.weights,
            interpolation=channel.interpolation,
          ),
        )
      }
    }
    let clip_handle = @animation.register_animation_clip_asset(clip)
    animations.set(name, clip_handle)
  }
  animations
}
