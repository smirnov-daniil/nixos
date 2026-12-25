{
  perSystem = {inputs', ...}: {
    packages.pecunia = inputs'.pecunia.packages.default;
    checks.pecunia = inputs'.pecunia.checks.pecunia;
  };
}
