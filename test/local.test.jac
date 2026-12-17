test "the registry's networks are read" {
    assert on_network('{"bridge": {}, "kind": {}}');
    assert not on_network('{"bridge": {}}');
    assert not on_network("");
}
