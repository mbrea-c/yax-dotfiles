# Nix primitives used from Yax.
{
  add = a: b: a + b;
  append = a: b: a ++ b;
  builtins = builtins;
  different = a: b: a != b;
  equal = a: b: a == b;
}
