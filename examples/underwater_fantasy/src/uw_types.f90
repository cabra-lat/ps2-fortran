!! Shared constants, palette zones, geometry containers, and simulation types
!! for Underwater Fantasy on Sony PlayStation 2.
module uw_types
  use, intrinsic :: iso_c_binding
  implicit none
  private

  ! Multi-resolution rendering presets (fits 4 MB GS eDRAM cleanly with Z24)
  integer, public, parameter :: RES_480P  = 1 ! 640x448  32-bit RGBA8888 Progressive (HDTV_480P)
  integer, public, parameter :: RES_720P  = 2 ! 640x360  32-bit RGBA8888 2x2 -> 1280x720p60 (HDTV_720P)
  integer, public, parameter :: RES_1080I = 3 ! 640x540  16-bit clean DTHE=0 3x2 -> 1920x1080i
  integer, public, parameter :: RES_448I  = 4 ! 640x448  32-bit RGBA8888 NTSC/PAL Interlaced-safe
  integer, public, parameter :: RES_224P  = 5 ! 640x224  32-bit RGBA8888 Non-interlaced 60Hz
  integer, public, parameter :: NUM_RES_MODES = 5
  integer, public, parameter :: SCREEN_W = 640
  integer, public, parameter :: SCREEN_H_INTERLACED = 480
  integer, public, parameter :: SCREEN_H_PROGRESSIVE = 448

  ! Abyssal Garden dual-zone palettes (no clipped 0/0/0 or 255/255/255 extremes)
  integer, public, parameter :: COL_DEEP_NAVY(3)    = [ 12,  64, 108]
  integer, public, parameter :: COL_MID_BLUE(3)     = [ 22, 114, 158]
  integer, public, parameter :: COL_SHALLOW_CYAN(3) = [ 68, 198, 224]
  integer, public, parameter :: COL_FOG_NAVY(3)     = [ 18,  98, 144]
  integer, public, parameter :: COL_FOG_CYAN(3)     = [ 42, 162, 198]
  integer, public, parameter :: COL_FOG_PURPLE(3)   = [ 90,  96, 174]
  integer, public, parameter :: COL_CREAM(3)        = [244, 238, 222]
  integer, public, parameter :: COL_AMBER(3)        = [236, 178,  92]
  integer, public, parameter :: COL_GOLD(3)         = [244, 212, 114]
  integer, public, parameter :: COL_MAGENTA(3)      = [220,  78, 168]
  integer, public, parameter :: COL_PURPLE(3)       = [142,  92, 198]
  integer, public, parameter :: COL_BIOLUM_CYAN(3)  = [ 76, 232, 226]

  ! Fog and camera clip range (horizon dissolves smoothly well before seabed perimeter)
  real(c_float), public, parameter :: FOG_START = 9.0_c_float
  real(c_float), public, parameter :: FOG_END   = 44.0_c_float
  real(c_float), public, parameter :: CAM_NEAR  = 1.2_c_float
  real(c_float), public, parameter :: CAM_FAR   = 58.0_c_float

  ! Zone hubs (World anchors matching Abyssal Garden vistas)
  real(c_float), public, parameter :: HUB_FLUKE_X =  0.0_c_float
  real(c_float), public, parameter :: HUB_FLUKE_Z = -24.0_c_float
  real(c_float), public, parameter :: HUB_SHIP_X  =  18.0_c_float
  real(c_float), public, parameter :: HUB_SHIP_Z  =  2.0_c_float
  real(c_float), public, parameter :: HUB_SPONGE_X = -20.0_c_float
  real(c_float), public, parameter :: HUB_SPONGE_Z = -4.0_c_float
  real(c_float), public, parameter :: HUB_GROTTO_X =  2.0_c_float
  real(c_float), public, parameter :: HUB_GROTTO_Z = 34.0_c_float

  ! Texture slots in GS eDRAM (2x512 16-bit caustics + 21x8-bit palettized)
  integer, public, parameter :: TEX_CAUSTIC_A     = 1
  integer, public, parameter :: TEX_CAUSTIC_B     = 2
  integer, public, parameter :: TEX_NOISE         = 3
  integer, public, parameter :: TEX_BLOOM         = 4
  integer, public, parameter :: TEX_PLANKTON      = 5
  integer, public, parameter :: TEX_BUBBLE        = 6
  integer, public, parameter :: TEX_KELP_BASE     = 7
  integer, public, parameter :: TEX_KELP_DETAIL   = 8
  integer, public, parameter :: TEX_CORAL_SPONGE  = 9
  integer, public, parameter :: TEX_CORAL_BRANCH  = 10
  integer, public, parameter :: TEX_CORAL_BRAIN   = 11
  integer, public, parameter :: TEX_FISH_SMALL    = 12
  integer, public, parameter :: TEX_MANTA         = 13
  integer, public, parameter :: TEX_ROCK_STRATA   = 14
  integer, public, parameter :: TEX_ROCK_MOSS     = 15
  integer, public, parameter :: TEX_ROCK_CRACKS   = 16
  integer, public, parameter :: TEX_SHIP_WOOD     = 17
  integer, public, parameter :: TEX_SHIP_DAMAGE   = 18
  integer, public, parameter :: TEX_SHIP_ALGAE    = 19
  integer, public, parameter :: TEX_WHALE_STONE   = 20
  integer, public, parameter :: TEX_MAG_TURF      = 21
  integer, public, parameter :: TEX_WATERBOX      = 22
  integer, public, parameter :: TEX_SEABED        = 23
  integer, public, parameter :: NUM_TEXTURES      = 23

  ! CLUT palette slots
  integer, public, parameter :: CLUT_OCEAN_BASE   = 1
  integer, public, parameter :: CLUT_KELP_BIO     = 2
  integer, public, parameter :: CLUT_CORAL_A      = 3
  integer, public, parameter :: CLUT_CORAL_B      = 4
  integer, public, parameter :: CLUT_CORAL_C      = 5
  integer, public, parameter :: CLUT_ANEMONE      = 6
  integer, public, parameter :: CLUT_CREATURES    = 7
  integer, public, parameter :: CLUT_STONE_TURF   = 8
  integer, public, parameter :: NUM_CLUTS         = 8

  ! Static pool sizes (zero runtime heap churn)
  integer, public, parameter :: MAX_SEABED_VERTS  = 4096
  integer, public, parameter :: MAX_SEABED_TRIS   = 7200
  integer, public, parameter :: MAX_ROCK_VERTS    = 4500
  integer, public, parameter :: MAX_ROCK_TRIS     = 6400
  integer, public, parameter :: MAX_SHIP_VERTS    = 2600
  integer, public, parameter :: MAX_SHIP_TRIS     = 2200
  integer, public, parameter :: MAX_WHALE_VERTS   = 1200
  integer, public, parameter :: MAX_WHALE_TRIS    = 960
  integer, public, parameter :: MAX_CORAL_MESHES  = 5
  integer, public, parameter :: MAX_CORAL_VERTS   = 600
  integer, public, parameter :: MAX_CORAL_TRIS    = 500
  integer, public, parameter :: MAX_FISH_MESHES   = 2
  integer, public, parameter :: MAX_FISH_VERTS    = 96
  integer, public, parameter :: MAX_FISH_TRIS     = 72
  integer, public, parameter :: MAX_MANTA_VERTS   = 192
  integer, public, parameter :: MAX_MANTA_TRIS    = 240

  ! Entity counts tuned cleanly for locked 30 FPS on EE + GS
  integer, public, parameter :: NUM_KELP_COLS     = 32
  integer, public, parameter :: NUM_CORAL_INST    = 42
  integer, public, parameter :: NUM_BOULDERS      = 12
  integer, public, parameter :: NUM_CRAGS         = 34
  integer, public, parameter :: NUM_FISH_SMALL    = 46
  integer, public, parameter :: NUM_FISH_MED      = 12
  integer, public, parameter :: NUM_FISH_TOTAL    = NUM_FISH_SMALL + NUM_FISH_MED
  integer, public, parameter :: NUM_MANTAS        = 3
  integer, public, parameter :: NUM_GODRAYS       = 18
  integer, public, parameter :: NUM_PLANKTON      = 240
  integer, public, parameter :: NUM_BUBBLES       = 72
  integer, public, parameter :: NUM_BLOOM_SOURCES = 18

  integer, public, parameter :: MAX_SORT_ITEMS    = 2048
  integer, public, parameter :: SORT_BINS         = 16

  type, public :: uw_tex_desc_t
    integer(c_int) :: vram_word = 0
    integer(c_int) :: width = 0
    integer(c_int) :: height = 0
    integer(c_int) :: tbw = 1
    integer(c_int) :: psm = 0
    integer(c_int) :: tcc = 1
    integer(c_int) :: tw = 7
    integer(c_int) :: th = 7
    integer(c_int) :: clut_id = 0
    integer(c_int) :: word_size = 0
  end type uw_tex_desc_t

  type, public :: uw_clut_desc_t
    integer(c_int) :: vram_word = 0
    integer(c_int) :: word_size = 0
  end type uw_clut_desc_t

  type, public :: uw_mesh_t
    integer :: nverts = 0
    integer :: ntris = 0
    integer :: tex_id = 1
    integer :: clut_override = 0
    logical :: backface_cull = .true.
    logical :: receive_caustics = .false.
    real(c_float), allocatable :: vx(:), vy(:), vz(:)
    real(c_float), allocatable :: nx(:), ny(:), nz(:)
    real(c_float), allocatable :: u(:), v(:)
    integer(c_int16_t), allocatable :: cr(:), cg(:), cb(:), ca(:)
    integer(c_int16_t), allocatable :: bone(:)
    integer, allocatable :: tri_i(:,:)
  end type uw_mesh_t

  type, public :: uw_kelp_t
    real(c_float) :: x, y, z, height, width, phase, speed
    integer :: segs
  end type uw_kelp_t

  type, public :: uw_coral_inst_t
    real(c_float) :: x, y, z, scale, yaw, phase
    integer :: kind, clut_id
  end type uw_coral_inst_t

  type, public :: uw_boulder_t
    real(c_float) :: x, y, z, base_y, radius, rot_x, rot_y, spin, phase
  end type uw_boulder_t

  type, public :: uw_crag_t
    real(c_float) :: x, y, z, rx, ry, rz, sx, sy, sz
    integer :: kind ! 1=canyon cliff crag, 2=grotto overhang arch, 3=magenta turf clump
  end type uw_crag_t

  type, public :: uw_fish_t
    real(c_float) :: x, y, z, vx, vy, vz, scale, phase
    integer :: species, r, g, b
  end type uw_fish_t

  type, public :: uw_manta_t
    real(c_float) :: cx, cy, cz, rx, rz, speed, phase, scale
    real(c_float) :: x, y, z, yaw
  end type uw_manta_t

  type, public :: uw_godray_t
    real(c_float) :: x, y, z, width, height, tilt, alpha, phase
    integer :: layer
  end type uw_godray_t

  type, public :: uw_particle_t
    real(c_float) :: x, y, z, size, speed, phase
    integer :: r, g, b, a
  end type uw_particle_t

  type, public :: uw_bloom_t
    real(c_float) :: x, y, z, size, phase
    integer :: r, g, b, a
  end type uw_bloom_t

  type, public :: uw_camera_t
    real(c_float) :: x, y, z, yaw, pitch
  end type uw_camera_t

  type, public :: uw_sort_item_t
    integer(c_int32_t) :: depth_key
    integer(c_int32_t) :: payload
  end type uw_sort_item_t

end module uw_types
