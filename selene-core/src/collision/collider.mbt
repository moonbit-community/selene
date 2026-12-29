// Copyright 2025 International Digital Economy Academy
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

///|
/// Component that controls whether an entity participates in world collisions.
#derive(Eq)
#selene.component
pub(all) struct Collider {
  mut active : Bool
  filter : CollisionFilter
  mut friction : Double
  mut restitution : Double
}

///|
pub extend Collider with Eq::{not_equal, equal}

///|
pub fn Collider::Collider(filter : CollisionFilter) -> Collider {
  { active: true, filter, friction: 0.5, restitution: 0.0, }
}

///|
pub fn Collider::with_material(
  filter : CollisionFilter,
  friction~ : Double = 0.5,
  restitution~ : Double = 0.0,
  active~ : Bool = true,
) -> Collider {
  { active, filter, friction, restitution, }
}

///|
priv struct ColliderWorldStore {
  resolved_velocities : @ecs.EntityTable[@velocity.Velocity]
  grounded_entities : Set[@ecs.Entity]
}

///|
let collider_world_store_key : @ecs.ResourceKey[ColliderWorldStore] = ResourceKey()

///|
fn ColliderWorldStore::ColliderWorldStore(
  world : @ecs.World,
) -> ColliderWorldStore {
  { resolved_velocities: EntityTable(world), grounded_entities: Set([]), }
}

///|
fn collider_world_store(
  world~ : @ecs.World = @ecs.require_current_world(),
) -> ColliderWorldStore {
  collider_world_store_key.get_or_insert_with(world, world => {
    ColliderWorldStore(world)
  })
}

///|
/// Contact event emitted by the fixed-step physics system.
pub struct ContactEvent {
  entity : @ecs.Entity
  other : @ecs.Entity
  started : Bool
  direction : @math.Vec2
}

///|
/// Contact event bus.
pub let contact_event_bus : @event.Events[ContactEvent] = Events()

///|
/// Effective post-solve velocities from the latest fixed step.
fn resolved_velocities() -> @ecs.EntityTable[@velocity.Velocity] {
  collider_world_store().resolved_velocities
}

///|
/// Entities grounded in the latest fixed step.
pub fn grounded_entities() -> Set[@ecs.Entity] {
  collider_world_store().grounded_entities
}

///|
fn push_contact_event(physics~ : PhysicsStep2D, event : ContactEvent) -> Unit {
  physics.contact_event_bus.send(event)
}

///|
pub fn is_grounded(entity : @ecs.Entity) -> Bool {
  grounded_entities().contains(entity)
}

///|
fn set_grounded(
  physics~ : PhysicsStep2D,
  entity : @ecs.Entity,
  grounded : Bool,
) -> Unit {
  let grounded_entities = physics.collisions.grounded_entities
  if grounded {
    grounded_entities.insert(entity)
  } else {
    grounded_entities.remove(entity)
  }
}

///|
/// Effective velocity produced by the latest fixed step.
pub fn resolved_velocity(entity : @ecs.Entity) -> @velocity.Velocity? {
  resolved_velocities().get(entity)
}

///|
/// Read-only results of the latest fixed physics step in one World.
struct PhysicsMotion {
  state : ColliderWorldStore
}

///|
pub fn PhysicsMotion::PhysicsMotion(world : @ecs.World) -> PhysicsMotion {
  { state: collider_world_store(world~), }
}

///|
pub fn PhysicsMotion::resolved_velocity(
  self : PhysicsMotion,
  entity : @ecs.Entity,
) -> @velocity.Velocity? {
  self.state.resolved_velocities.get(entity)
}

///|
pub fn PhysicsMotion::is_grounded(
  self : PhysicsMotion,
  entity : @ecs.Entity,
) -> Bool {
  self.state.grounded_entities.contains(entity)
}

///|
pub impl @ecs.SystemParam for PhysicsMotion with fn prepare(world) {
  let motion = PhysicsMotion(world)
  _ => motion
}

///|
pub extend PhysicsMotion with @ecs.SystemParam::{prepare}
