tests: let
  source = ../../packages + "/${builtins.baseNameOf tests}";
in ''
  cp -r ${source} source
  chmod -R u+w source
  cp ${tests}/test_*.py source/
  cd source
''
