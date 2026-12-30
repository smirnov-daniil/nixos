lib: {
  binds = lib.mkOption {
    type = lib.types.attrsOf lib.types.anything;
    default = {};
  };
  renderDrmDevice = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
  };
}
