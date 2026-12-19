{inputs, ...}: {
  perSystem = {system, ...}: {
    packages.skinem-server = inputs.skinem.packages.${system}.skinem-server.overrideAttrs (old: {
      postPatch =
        (old.postPatch or "")
        + ''
          cat > server/src/tuple-get.cpp <<'EOF'
          #include <tuple>
          #include <boost/system/error_code.hpp>
          using ErrorCode = boost::system::error_code;
          template ErrorCode& std::get<0, ErrorCode>(std::tuple<ErrorCode>&) noexcept;
          EOF
          echo 'target_sources(skinem-server PRIVATE src/tuple-get.cpp)' >> server/CMakeLists.txt
        '';
    });
  };
}
