{ pkgs ? import <nixpkgs> {} }:

(pkgs.mkShell.override { stdenv = pkgs.gcc14Stdenv; }) {
  name = "libgfortran-ps2-dev";

  nativeBuildInputs = with pkgs; [
    gdb
    gnumake
    bison
    flex
    texinfo
    m4
    perl
    gawk
    patch
    diffstat
    diffutils
    gnused
    gnugrep
    findutils
    coreutils
    git
    curl
    wget
    gnutar
    xz
    bzip2
    gzip
    zstd
    pkg-config
    autoconf269
    automake
    libtool
    python3
    cmake
    file
    which
    iputils
    fortran-fpm
  ];

  buildInputs = with pkgs; [
    gmp
    mpfr
    libmpc
    isl
    zlib
    zstd
    ncurses
  ];

  shellHook = ''
    export PS2DEV="''${PS2DEV:-${toString ./.}/.ps2dev}"
    export PS2SDK="$PS2DEV/ps2sdk"
    export PATH="$PS2DEV/bin:$PS2DEV/ee/bin:$PS2DEV/iop/bin:$PS2DEV/dvp/bin:$PS2SDK/bin:$PATH"
    # GCC's configure checks GMP/MPFR/MPC/ISL headers & libs; Nix exposes them via NIX_CFLAGS_COMPILE / LDFLAGS
    export NIX_HARDENING_ENABLE=""
  '';
}
