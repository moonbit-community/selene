///|
pub fn AnimationTransitions::get_main_animation(
  self : AnimationTransitions,
) -> AnimationNodeIndex? {
  self.main
}

///|
pub fn bind_skinned_mesh(
  entity : @ecs.Entity,
  binding : SkinnedMeshBinding3D,
) -> Unit {
  skinned_meshes().set(entity, binding)
}

///|
pub fn bind_morph_mesh(
  entity : @ecs.Entity,
  binding : MorphMeshBinding3D,
) -> Unit {
  morphed_meshes().set(entity, binding)
}

///|
pub fn clear_skinned_mesh(entity : @ecs.Entity) -> Unit {
  skinned_meshes().remove(entity)
}

///|
pub fn clear_morph_mesh(entity : @ecs.Entity) -> Unit {
  morphed_meshes().remove(entity)
}

///|
fn curve_end_time(curve : VariableCurve) -> Double {
  match curve {
    Scalar(_, keys, _) =>
      if keys.length() == 0 {
        0.0
      } else {
        keys[keys.length() - 1].time
      }
    Vec3(_, keys, _) =>
      if keys.length() == 0 {
        0.0
      } else {
        keys[keys.length() - 1].time
      }
    Quat(_, keys, _) =>
      if keys.length() == 0 {
        0.0
      } else {
        keys[keys.length() - 1].time
      }
    Weights(_, keys, _) =>
      if keys.length() == 0 {
        0.0
      } else {
        keys[keys.length() - 1].time
      }
  }
}

///|
#derive(Eq, Hash)
priv struct AnimationPropertyKey {
  entity : @ecs.Entity
  field : AnimatedFieldHandle
}

///|
priv struct AnimationSampleBuffer {
  normal : Array[(AnimatedValue, Double)]
  additive : Array[(AnimatedValue, Double)]
}

///|
let translation_field_ref : Ref[AnimatedFieldHandle?] = Ref(None)

///|
let rotation_field_ref : Ref[AnimatedFieldHandle?] = Ref(None)

///|
let scale_field_ref : Ref[AnimatedFieldHandle?] = Ref(None)

///|
let morph_weights_field_ref : Ref[AnimatedFieldHandle?] = Ref(None)

///|
let texture_atlas_index_field_ref : Ref[AnimatedFieldHandle?] = Ref(None)

///|
pub fn transform_translation_field() -> AnimatedFieldHandle {
  match translation_field_ref.val {
    Some(handle) => handle
    None => {
      let handle = register_animated_field({
        name: "Transform.translation",
        kind: Vec3,
        sample: fn(world, entity) {
          let transform = @transform.local_transform(world~, entity).unwrap_or_default()
          Vec3(transform.translation)
        },
        apply: fn(world, entity, value) {
          guard! value is Vec3(translation)
          guard @transform.local_transform(world~, entity) is Some(transform) else {
            return
          }
          @transform.set_local_transform(
            world~,
            entity,
            transform.with_translation(translation),
          )
        },
      })
      translation_field_ref.val = Some(handle)
      handle
    }
  }
}

///|
pub fn transform_rotation_field() -> AnimatedFieldHandle {
  match rotation_field_ref.val {
    Some(handle) => handle
    None => {
      let handle = register_animated_field({
        name: "Transform.rotation",
        kind: Quat,
        sample: fn(world, entity) {
          let transform = @transform.local_transform(world~, entity).unwrap_or_default()
          Quat(transform.rotation.to_quat())
        },
        apply: fn(world, entity, value) {
          guard! value is Quat(quat)
          guard @math.Rotation3::try_from_quat(quat) is Some(rotation) else {
            return
          }
          guard @transform.local_transform(world~, entity) is Some(transform) else {
            return
          }
          @transform.set_local_transform(
            world~,
            entity,
            transform.with_rotation(rotation),
          )
        },
      })
      rotation_field_ref.val = Some(handle)
      handle
    }
  }
}

///|
pub fn transform_scale_field() -> AnimatedFieldHandle {
  match scale_field_ref.val {
    Some(handle) => handle
    None => {
      let handle = register_animated_field({
        name: "Transform.scale",
        kind: Vec3,
        sample: fn(world, entity) {
          let transform = @transform.local_transform(world~, entity).unwrap_or_default()
          Vec3(transform.scale)
        },
        apply: fn(world, entity, value) {
          guard! value is Vec3(scale)
          guard @transform.local_transform(world~, entity) is Some(transform) else {
            return
          }
          @transform.set_local_transform(
            world~,
            entity,
            transform.with_scale(scale),
          )
        },
      })
      scale_field_ref.val = Some(handle)
      handle
    }
  }
}

///|
fn morph_weights_of(target_entity : @ecs.Entity) -> Array[Double] {
  for _, binding in morphed_meshes() {
    if binding.target_entity == target_entity {
      return binding.morph_weights.copy()
    }
  }
  for _, binding in skinned_meshes() {
    if binding.target_entity == target_entity {
      return binding.morph_weights.copy()
    }
  }
  []
}

///|
fn set_target_morph_weights(
  target_entity : @ecs.Entity,
  weights : Array[Double],
) -> Unit {
  for binding in morphed_meshes().values() {
    if binding.target_entity == target_entity {
      binding.morph_weights = weights.copy()
    }
  }
  for binding in skinned_meshes().values() {
    if binding.target_entity == target_entity {
      binding.morph_weights = weights.copy()
    }
  }
}

///|
pub fn morph_weights_field() -> AnimatedFieldHandle {
  match morph_weights_field_ref.val {
    Some(handle) => handle
    None => {
      let handle = register_animated_field({
        name: "Morph.weights",
        kind: Weights,
        sample: fn(_world, entity) { Weights(morph_weights_of(entity)) },
        apply: fn(_world, entity, value) {
          guard! value is Weights(weights)
          set_target_morph_weights(entity, weights)
        },
      })
      morph_weights_field_ref.val = Some(handle)
      handle
    }
  }
}

///|
pub fn texture_atlas_index_field() -> AnimatedFieldHandle {
  match texture_atlas_index_field_ref.val {
    Some(handle) => handle
    None => {
      let handle = register_animated_field({
        name: "Sprite.texture_atlas.index",
        kind: Scalar,
        sample: fn(world, entity) {
          let query_sprite : @ecs.Query[@ecs.Single[@sprite.Sprite]] = world.query()
          let index = query_sprite
            .get(entity)
            .bind(fn(sprite) {
              sprite.texture_atlas.map(fn(texture_atlas) {
                texture_atlas.index.to_double()
              })
            })
            .unwrap_or(0.0)
          Scalar(index)
        },
        apply: fn(world, entity, value) {
          let query_sprite : @ecs.Query[@ecs.Single[@sprite.Sprite]] = world.query()
          guard! value is Scalar(frame)
          guard query_sprite.get(entity).map(value => value.0) is Some(sprite) else {
            return
          }
          guard sprite.texture_atlas is Some(texture_atlas) else { return }
          let next_index = if frame < 0.0 { 0 } else { frame.round().to_int() }
          let updated_atlas = { ..texture_atlas, index: next_index, }
          world.set_component(
            entity,
            ({ ..sprite, texture_atlas: Some(updated_atlas), } : @sprite.Sprite),
          )
        },
      })
      discrete_animated_fields.insert(handle) |> ignore
      texture_atlas_index_field_ref.val = Some(handle)
      handle
    }
  }
}

///|
fn entity_name_path(
  world~ : @ecs.World,
  entity : @ecs.Entity,
) -> Array[String]? {
  let segments : Array[String] = []
  let mut current : @ecs.Entity? = Some(entity)
  while current is Some(node) {
    guard @name.name_of(world~, node) is Some(name) else { return None }
    segments.push(name)
    current = world.get_parent(node)
  }
  let output : Array[String] = []
  let mut index = segments.length() - 1
  while index >= 0 {
    output.push(segments[index])
    index -= 1
  }
  Some(output)
}

///|
pub fn animation_target_id_of(
  world~ : @ecs.World,
  entity : @ecs.Entity,
) -> AnimationTargetId? {
  if (world.get_component(entity) : AnimationTargetId?) is Some(target) {
    return Some(target)
  }
  entity_name_path(world~, entity).map(AnimationTargetId::from_names)
}

///|
fn cubic_hermite_basis(alpha : Double) -> (Double, Double, Double, Double) {
  let t = @cmp.maximum(0.0, @cmp.minimum(1.0, alpha))
  let t2 = t * t
  let t3 = t2 * t
  (2.0 * t3 - 3.0 * t2 + 1.0, t3 - 2.0 * t2 + t, -2.0 * t3 + 3.0 * t2, t3 - t2)
}

///|
fn sample_scalar(
  keys : Array[ScalarKeyframe],
  time : Double,
  interpolation : ChannelInterpolation,
) -> Double {
  if keys.length() == 0 {
    return 0.0
  }
  if keys.length() == 1 || time <= keys[0].time {
    return keys[0].value
  }
  let last_index = keys.length() - 1
  if time >= keys[last_index].time {
    return keys[last_index].value
  }
  for index in 0..<last_index {
    let lhs = keys[index]
    let rhs = keys[index + 1]
    if time < lhs.time || time > rhs.time {
      continue
    }
    if interpolation is Step {
      if rhs.time <= lhs.time || time < rhs.time {
        return lhs.value
      }
      continue
    }
    if rhs.time <= lhs.time {
      return lhs.value
    }
    let alpha = @cmp.maximum(
      0.0,
      @cmp.minimum(1.0, (time - lhs.time) / (rhs.time - lhs.time)),
    )
    if interpolation is CubicSpline &&
      lhs.out_tangent is Some(lhs_out) &&
      rhs.in_tangent is Some(rhs_in) {
      let (h00, h10, h01, h11) = cubic_hermite_basis(alpha)
      let dt = rhs.time - lhs.time
      return lhs.value * h00 +
        lhs_out * dt * h10 +
        rhs.value * h01 +
        rhs_in * dt * h11
    }
    return lhs.value * (1.0 - alpha) + rhs.value * alpha
  }
  keys[last_index].value
}

///|
fn sample_vec3(
  keys : Array[Vec3Keyframe],
  time : Double,
  interpolation : ChannelInterpolation,
) -> @math.Vec3 {
  if keys.length() == 0 {
    return @math.Vec3::zero()
  }
  if keys.length() == 1 || time <= keys[0].time {
    return keys[0].value
  }
  let last_index = keys.length() - 1
  if time >= keys[last_index].time {
    return keys[last_index].value
  }
  for index in 0..<last_index {
    let lhs = keys[index]
    let rhs = keys[index + 1]
    if time < lhs.time || time > rhs.time {
      continue
    }
    if interpolation is Step {
      if rhs.time <= lhs.time || time < rhs.time {
        return lhs.value
      }
      continue
    }
    if rhs.time <= lhs.time {
      return lhs.value
    }
    let alpha = @cmp.maximum(
      0.0,
      @cmp.minimum(1.0, (time - lhs.time) / (rhs.time - lhs.time)),
    )
    if interpolation is CubicSpline &&
      lhs.out_tangent is Some(lhs_out) &&
      rhs.in_tangent is Some(rhs_in) {
      let (h00, h10, h01, h11) = cubic_hermite_basis(alpha)
      let dt = rhs.time - lhs.time
      return lhs.value.scalar_mul(h00) +
        lhs_out.scalar_mul(dt * h10) +
        rhs.value.scalar_mul(h01) +
        rhs_in.scalar_mul(dt * h11)
    }
    return lhs.value.lerp(rhs.value, alpha)
  }
  keys[last_index].value
}

///|
fn sample_quat(
  keys : Array[QuatKeyframe],
  time : Double,
  interpolation : ChannelInterpolation,
) -> @math.Quat {
  if keys.length() == 0 {
    return @math.Quat::identity()
  }
  if keys.length() == 1 || time <= keys[0].time {
    return keys[0].value
  }
  let last_index = keys.length() - 1
  if time >= keys[last_index].time {
    return keys[last_index].value
  }
  for index in 0..<last_index {
    let lhs = keys[index]
    let rhs = keys[index + 1]
    if time < lhs.time || time > rhs.time {
      continue
    }
    if interpolation is Step {
      if rhs.time <= lhs.time || time < rhs.time {
        return lhs.value
      }
      continue
    }
    if rhs.time <= lhs.time {
      return lhs.value
    }
    let alpha = @cmp.maximum(
      0.0,
      @cmp.minimum(1.0, (time - lhs.time) / (rhs.time - lhs.time)),
    )
    if interpolation is CubicSpline &&
      lhs.out_tangent is Some(lhs_out) &&
      rhs.in_tangent is Some(rhs_in) {
      let (h00, h10, h01, h11) = cubic_hermite_basis(alpha)
      let dt = rhs.time - lhs.time
      return @math.Quat(
        lhs.value.x * h00 +
        lhs_out.x * dt * h10 +
        rhs.value.x * h01 +
        rhs_in.x * dt * h11,
        lhs.value.y * h00 +
        lhs_out.y * dt * h10 +
        rhs.value.y * h01 +
        rhs_in.y * dt * h11,
        lhs.value.z * h00 +
        lhs_out.z * dt * h10 +
        rhs.value.z * h01 +
        rhs_in.z * dt * h11,
        lhs.value.w * h00 +
        lhs_out.w * dt * h10 +
        rhs.value.w * h01 +
        rhs_in.w * dt * h11,
      ).normalize_or_identity()
    }
    let start = @math.Rotation3::try_from_quat(lhs.value).unwrap_or_default()
    let end = @math.Rotation3::try_from_quat(rhs.value).unwrap_or_default()
    return start.slerp(end, alpha).to_quat()
  }
  keys[last_index].value
}
