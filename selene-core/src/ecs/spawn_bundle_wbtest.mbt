///|
test "a reusable bundle spawns directly into the final table" {
  let world = World()
  let a : ComponentStore[Int32] = ComponentStore(world)
  let b : ComponentStore[String] = ComponentStore(world)
  let c : ComponentStore[Bool] = ComponentStore(world)
  let bundle = c
    .spawn_plan(world)
    .combine(a.spawn_plan(world).combine(b.spawn_plan(world)))
  let first = bundle.spawn((true, (11, "first")))
  let second = bundle.spawn((false, (22, "second")))
  assert_eq(a.storage.tables.length(), 1)
  assert_eq(
    a.storage.table_ids.get([a.component, b.component, c.component]),
    Some(0),
  )
  assert_eq(a.storage.tables[0].entities.map(entity => entity.id()), [
    first.id(),
    second.id(),
  ])
  assert_true(alive_in_world(world)(first))
  assert_eq(a.get(first), Some(11))
  assert_eq(b.get(second), Some("second"))
  assert_eq(c.get(second), Some(false))

  b.set(first, "updated")
  assert_eq(b.get(first), Some("updated"))
  assert_eq(a.storage.tables.length(), 1)
  assert_eq(c.get(first), Some(true))
  assert_eq(a.get(second), Some(22))
  assert_eq(b.get(second), Some("second"))
}

///|
#panic
test "a spawn bundle rejects a repeated component across layouts" {
  let world = World()
  let a : ComponentStore[Int32] = ComponentStore(world)
  let b : ComponentStore[Int32] = ComponentStore(world)
  let pair = a.spawn_plan(world).combine(b.spawn_plan(world))
  ignore(pair.combine(a.spawn_plan(world)))
}

///|
#panic
test "a spawn bundle cannot allocate an entity in a foreign world" {
  let world = World()
  let other = World()
  let store : ComponentStore[Int32] = ComponentStore(world)
  ignore(commands(other).spawn_prepared(store.spawn_plan(world), 1))
}

///|
#panic
test "a spawn draft rejects duplicate columns" {
  let world = World()
  let store : ComponentStore[Int32] = ComponentStore(world)
  let draft = commands(world).draft()
  draft.add_to(store, 1)
  draft.add_to(store, 2)
}

///|
#panic
test "a spawn draft cannot spawn twice" {
  let world = World()
  let draft = commands(world).draft()
  ignore(draft.spawn())
  ignore(draft.spawn())
}
