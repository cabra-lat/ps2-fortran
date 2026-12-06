!! Dual-zone Abyssal Garden world population & real-time animation step:
!! tall kelp cathedrals, sponge reef gardens, flanked canyon crags, Grotto arch,
!! magenta floor turf, schooling fish, manta rays, mist boulders, sparkles, bubbles.
module uw_sim
  use, intrinsic :: iso_c_binding
  use ps2sdk
  use uw_types
  use uw_math_cop2
  use uw_mesh_geom
  use uw_sim_camera
  implicit none
  private

  type(uw_kelp_t),       public, save :: g_kelp(NUM_KELP_COLS)
  type(uw_coral_inst_t), public, save :: g_corals(NUM_CORAL_INST)
  type(uw_boulder_t),    public, save :: g_boulders(NUM_BOULDERS)
  type(uw_crag_t),       public, save :: g_crags(NUM_CRAGS)
  type(uw_fish_t),       public, save :: g_fish(NUM_FISH_TOTAL)
  type(uw_manta_t),      public, save :: g_mantas(NUM_MANTAS)
  type(uw_godray_t),     public, save :: g_godrays(NUM_GODRAYS)
  type(uw_particle_t),   public, save :: g_plankton(NUM_PLANKTON)
  type(uw_particle_t),   public, save :: g_bubbles(NUM_BUBBLES)
  type(uw_bloom_t),      public, save :: g_blooms(NUM_BLOOM_SOURCES)
  real(c_float),         public, save :: g_last_part_ms = 0.0_c_float

  public :: g_cam, g_pad0, g_look_tx, g_look_ty, g_look_tz, g_use_lookat, g_req_res_mode
  public :: uw_sim_set_scripted_camera, uw_sim_handle_pad
  public :: uw_particle_pool_bytes, uw_sim_init, uw_sim_step

contains

  integer(c_size_t) function uw_particle_pool_bytes() result(bytes)
    bytes = size(g_kelp, kind=c_size_t) * 32_c_size_t + &
            size(g_corals, kind=c_size_t) * 32_c_size_t + &
            size(g_boulders, kind=c_size_t) * 36_c_size_t + &
            size(g_crags, kind=c_size_t) * 40_c_size_t + &
            size(g_fish, kind=c_size_t) * 48_c_size_t + &
            size(g_mantas, kind=c_size_t) * 48_c_size_t + &
            size(g_godrays, kind=c_size_t) * 36_c_size_t + &
            size(g_plankton, kind=c_size_t) * 40_c_size_t + &
            size(g_bubbles, kind=c_size_t) * 40_c_size_t + &
            size(g_blooms, kind=c_size_t) * 36_c_size_t
  end function uw_particle_pool_bytes

  pure real(c_float) function rng_val(seed, idx) result(r)
    integer, intent(in) :: seed, idx
    integer(c_int64_t), parameter :: M32 = int(z'ffffffff', c_int64_t)
    integer(c_int64_t) :: n, s64, i64
    s64 = iand(int(seed, c_int64_t), M32)
    i64 = iand(int(idx,  c_int64_t), M32)
    n = iand(s64 * 747796405_c_int64_t, M32) + iand(i64 * 289133645_c_int64_t, M32) + 1013904223_c_int64_t
    n = iand(n, M32)
    n = iand(ieor(n, ishft(n, -15)) * 224682251_c_int64_t, M32)
    n = ieor(n, ishft(n, -13))
    r = real(iand(n, 65535_c_int64_t), c_float) / 65535.0_c_float
  end function rng_val

  subroutine clear_camera_pockets(rx, rz, min_r)
    real(c_float), intent(inout) :: rx, rz
    real(c_float), intent(in) :: min_r
    real(c_float), parameter :: CX(9) = [ &
      -3.2_c_float,  3.2_c_float, 12.5_c_float,  6.8_c_float, -6.0_c_float, &
     -11.5_c_float, -8.5_c_float,  2.0_c_float,-18.5_c_float ]
    real(c_float), parameter :: CZ(9) = [ &
     -38.0_c_float,-31.5_c_float,-22.5_c_float,-11.5_c_float,-10.0_c_float, &
     -13.8_c_float, 15.5_c_float, 16.5_c_float, -8.0_c_float ]
    integer :: k
    real(c_float) :: dx, dz, d
    do k = 1, 9
      dx = rx - CX(k); dz = rz - CZ(k)
      d = sqrt(dx*dx + dz*dz)
      if (d < min_r) then
        if (d < 0.05_c_float) then
          rx = CX(k) + min_r
        else
          rx = CX(k) + (dx / d) * min_r
          rz = CZ(k) + (dz / d) * min_r
        end if
      end if
    end do
  end subroutine clear_camera_pockets

  subroutine init_kelp_forest()
    integer :: i
    real(c_float) :: rx, rz, ang, rad
    real(c_float), parameter :: KX(24) = [ &
      -10.5_c_float, -8.0_c_float,  9.2_c_float, 13.5_c_float, & ! Whale sanctuary flanks
      -17.2_c_float,-14.5_c_float,-12.2_c_float, -9.8_c_float, & ! Cathedral front-mid avenue
      -19.0_c_float,-16.0_c_float,-13.8_c_float,-11.0_c_float, & ! Cathedral upper nave
      -18.2_c_float,-15.0_c_float,-12.0_c_float,-16.8_c_float, & ! Cathedral deep background
       -5.5_c_float, -2.5_c_float,  2.8_c_float,  5.5_c_float, & ! Light-rays basin (-8..+6, z=0..9)
      -26.5_c_float,-24.0_c_float,-19.5_c_float,-28.5_c_float ] ! Sponge garden horizon backdrop
    real(c_float), parameter :: KZ(24) = [ &
      -25.5_c_float,-20.0_c_float,-27.5_c_float,-29.0_c_float, &
      -16.5_c_float,-18.0_c_float,-19.5_c_float,-17.5_c_float, &
      -21.5_c_float,-24.0_c_float,-23.0_c_float,-25.5_c_float, &
      -27.5_c_float,-29.0_c_float,-30.0_c_float,-25.0_c_float, &
        4.5_c_float,  1.5_c_float,  3.5_c_float,  7.5_c_float, &
        4.5_c_float,  7.5_c_float,  9.5_c_float,  0.5_c_float ]

    do i = 1, NUM_KELP_COLS
      if (i <= 24) then
        rx = KX(i); rz = KZ(i)
      else
        ang = rng_val(23, i) * 6.2831853_c_float
        rad = 12.0_c_float + rng_val(29, i) * 20.0_c_float
        rx = rad * cos(ang) - 6.0_c_float
        rz = rad * sin(ang)
        if ((rx - HUB_FLUKE_X)**2 + (rz - HUB_FLUKE_Z)**2 < 8.5_c_float**2) rx = rx - 10.0_c_float
        if ((rx - HUB_SHIP_X)**2  + (rz - HUB_SHIP_Z)**2  < 13.5_c_float**2) rx = -abs(rx) - 4.0_c_float
        if (abs(rx - HUB_GROTTO_X) < 9.0_c_float .and. rz > 18.0_c_float) rx = merge(-14.0_c_float, 16.0_c_float, rx < 2.0_c_float)
        if (rx > 4.0_c_float .and. rx < 16.0_c_float .and. rz > -28.0_c_float .and. rz < -14.0_c_float) rx = 18.0_c_float
        call clear_camera_pockets(rx, rz, 5.5_c_float)
      end if
      g_kelp(i)%x = rx
      g_kelp(i)%z = rz
      g_kelp(i)%y = seabed_height(rx, rz) - 0.6_c_float
      if (i >= 5 .and. i <= 16) then
        g_kelp(i)%height = 24.5_c_float + rng_val(31, i) * 6.5_c_float
        g_kelp(i)%width  = 1.15_c_float + rng_val(37, i) * 0.45_c_float
      else
        g_kelp(i)%height = 14.5_c_float + rng_val(31, i) * 9.0_c_float
        g_kelp(i)%width  = 1.05_c_float + rng_val(37, i) * 0.45_c_float
      end if
      g_kelp(i)%phase  = rng_val(41, i) * 6.2831853_c_float
      g_kelp(i)%speed  = 0.70_c_float + rng_val(43, i) * 0.45_c_float
      g_kelp(i)%segs   = 8
    end do
  end subroutine init_kelp_forest

  subroutine init_sponges_and_corals()
    integer :: i
    real(c_float) :: rx, rz, ang, rad
    real(c_float), parameter :: HX(15) = [ &
      -17.2_c_float,-20.2_c_float,-23.5_c_float,-18.8_c_float,-15.8_c_float,-22.2_c_float,-25.5_c_float, & ! Sponge garden
       -6.4_c_float,  5.6_c_float, -7.2_c_float,  6.2_c_float, &                                           ! Whale flanking reef
       -2.5_c_float,  6.2_c_float,  1.2_c_float, -0.5_c_float ]                                            ! Grotto sponges
    real(c_float), parameter :: HZ(15) = [ &
       -7.5_c_float, -4.5_c_float, -2.5_c_float, -1.2_c_float, -3.5_c_float, -7.8_c_float, -5.8_c_float, &
      -29.0_c_float,-28.5_c_float,-25.5_c_float,-25.0_c_float, &
       24.5_c_float, 25.5_c_float, 29.0_c_float, 23.0_c_float ]
    integer, parameter :: HK(15) = [ 1, 2, 1, 3, 2, 3, 4,   3, 4, 1, 3,   2, 5, 2, 5 ]

    do i = 1, NUM_CORAL_INST
      if (i <= 15) then
        rx = HX(i); rz = HZ(i)
        g_corals(i)%kind = HK(i)
      else if (i <= 26) then
        ang = real(i - 15, c_float) * 0.56_c_float + rng_val(53, i) * 0.3_c_float
        rad = 3.0_c_float + rng_val(59, i) * 6.5_c_float
        rx = HUB_SPONGE_X + rad * cos(ang)
        rz = HUB_SPONGE_Z + rad * sin(ang)
        g_corals(i)%kind = mod(i, 5) + 1
      else if (i <= 34) then
        rx = HUB_GROTTO_X + (rng_val(61, i) - 0.5_c_float) * 15.0_c_float
        rz = 22.0_c_float + rng_val(67, i) * 16.0_c_float
        g_corals(i)%kind = merge(2, merge(5, 4, mod(i, 3) == 0), mod(i, 2) == 0)
      else
        ang = rng_val(71, i) * 6.2831853_c_float
        rad = 11.0_c_float + rng_val(73, i) * 15.0_c_float
        rx = rad * cos(ang); rz = rad * sin(ang)
        g_corals(i)%kind = mod(i, 5) + 1
      end if
      call clear_camera_pockets(rx, rz, 3.8_c_float)
      g_corals(i)%x = rx; g_corals(i)%z = rz
      g_corals(i)%y = seabed_height(rx, rz) - 0.14_c_float
      if (i >= 8 .and. i <= 11) then
        g_corals(i)%scale = 1.05_c_float + rng_val(79, i) * 0.25_c_float
      else
        g_corals(i)%scale = merge(1.65_c_float, 1.25_c_float, i <= 15) + rng_val(79, i) * 0.65_c_float
      end if
      g_corals(i)%yaw   = rng_val(83, i) * 6.2831853_c_float
      g_corals(i)%phase = rng_val(89, i) * 6.2831853_c_float
      select case (g_corals(i)%kind)
        case (1); g_corals(i)%clut_id = CLUT_CORAL_A
        case (2); g_corals(i)%clut_id = CLUT_CORAL_B
        case (3); g_corals(i)%clut_id = CLUT_CORAL_C
        case default; g_corals(i)%clut_id = CLUT_ANEMONE
      end select
    end do
  end subroutine init_sponges_and_corals

  subroutine init_crags_arch_and_turf()
    integer :: i
    real(c_float) :: rx, rz
    ! 10 Outer Canyon Cliff Spires framing Shipwreck, Sponge & Grotto flanks WITHOUT blocking vistas
    real(c_float), parameter :: CX(10) = [ &
       29.5_c_float, 25.0_c_float, 28.5_c_float, & ! East outer flanks BEHIND Shipwreck (pose_2 unobstructed!)
      -34.0_c_float,-30.0_c_float, &               ! Far west outer flanks behind Sponge Garden
      -15.5_c_float, 18.5_c_float,-17.0_c_float, 20.0_c_float, & ! Wide Purple Grotto canyon cliffs (pose_6 wide open!)
       15.5_c_float ]                               ! Light-Rays distant right canyon wall
    real(c_float), parameter :: CZ(10) = [ &
        9.5_c_float, 16.5_c_float, -6.5_c_float, &
       -5.0_c_float, 14.0_c_float, &
       29.5_c_float, 30.0_c_float, 42.0_c_float, 42.0_c_float, &
       20.0_c_float ]
    real(c_float), parameter :: CS(10) = [ &
       1.25_c_float, 1.35_c_float, 1.20_c_float, &
       1.30_c_float, 1.35_c_float, &
       1.25_c_float, 1.25_c_float, 1.35_c_float, 1.35_c_float, 1.20_c_float ]
    ! Lush magenta floor turf patches placed cleanly across all 4 vista foregrounds
    real(c_float), parameter :: TX(23) = [ &
      -4.2_c_float,  2.8_c_float, -1.6_c_float,  4.8_c_float, -5.8_c_float, & ! Whale Sanctuary foreground (gracefully framed!)
     -13.2_c_float,-16.0_c_float,-18.5_c_float,-14.8_c_float, &               ! Sponge Garden foreground
      -6.2_c_float, -3.5_c_float,  0.2_c_float,  2.8_c_float, &               ! Light-Rays basin floor
      -3.8_c_float,  1.8_c_float,  6.2_c_float, -6.5_c_float,  0.2_c_float, & ! Purple Grotto glowing carpet
       4.2_c_float, -1.8_c_float,  7.2_c_float, -7.2_c_float,  2.4_c_float ]
    real(c_float), parameter :: TZ(23) = [ &
     -29.5_c_float,-29.0_c_float,-27.5_c_float,-26.5_c_float,-25.0_c_float, &
      -8.5_c_float,-10.2_c_float, -5.8_c_float, -3.5_c_float, &
       7.5_c_float,  9.2_c_float,  6.5_c_float,  8.5_c_float, &
      21.5_c_float, 22.0_c_float, 24.5_c_float, 25.0_c_float, 27.5_c_float, &
      29.5_c_float, 31.5_c_float, 33.0_c_float, 34.5_c_float, 37.0_c_float ]

    do i = 1, 10
      g_crags(i)%kind = 1
      g_crags(i)%x = CX(i); g_crags(i)%z = CZ(i)
      g_crags(i)%y = seabed_height(CX(i), CZ(i)) - 1.2_c_float
      g_crags(i)%rx = 0.0_c_float
      g_crags(i)%ry = rng_val(101, i) * 6.2831853_c_float
      g_crags(i)%rz = 0.0_c_float
      g_crags(i)%sx = CS(i); g_crags(i)%sy = min(1.50_c_float, CS(i) + 0.10_c_float); g_crags(i)%sz = CS(i)
    end do

    ! Index 11: Natural Sculpted Rock Arch spanning the Purple Grotto cavern
    g_crags(11)%kind = 2
    g_crags(11)%x = HUB_GROTTO_X; g_crags(11)%z = HUB_GROTTO_Z
    g_crags(11)%y = seabed_height(HUB_GROTTO_X, HUB_GROTTO_Z) - 1.8_c_float
    g_crags(11)%rx = 0.0_c_float; g_crags(11)%ry = 0.06_c_float; g_crags(11)%rz = 0.0_c_float
    g_crags(11)%sx = 1.25_c_float; g_crags(11)%sy = 1.18_c_float; g_crags(11)%sz = 1.15_c_float

    ! Indices 12..34: Vibrant Magenta Seafloor Turf Clumps
    do i = 12, NUM_CRAGS
      rx = TX(i - 11); rz = TZ(i - 11)
      g_crags(i)%kind = 3
      g_crags(i)%x = rx; g_crags(i)%z = rz
      g_crags(i)%y = seabed_height(rx, rz) - 0.08_c_float
      g_crags(i)%rx = 0.0_c_float
      g_crags(i)%ry = rng_val(131, i) * 3.14159_c_float
      g_crags(i)%rz = 0.0_c_float
      g_crags(i)%sx = 1.25_c_float + rng_val(137, i) * 0.65_c_float
      g_crags(i)%sy = 0.95_c_float + rng_val(139, i) * 0.50_c_float
      g_crags(i)%sz = g_crags(i)%sx
    end do
  end subroutine init_crags_arch_and_turf

  subroutine uw_sim_init()
    integer :: i
    real(c_float) :: rx, rz, ang, rad

    call uw_sim_camera_init()
    call init_kelp_forest()
    call init_sponges_and_corals()
    call init_crags_arch_and_turf()

    ! Grounded boulders (1..4 scattered reefs, 5..6 seating Shipwreck stern/keel), plus high mist boulders (7..12)
    do i = 1, NUM_BOULDERS
      if (i <= 4) then
        ang = real(i - 1, c_float) * 1.5708_c_float + 0.5_c_float
        rad = 12.0_c_float + rng_val(149, i) * 14.0_c_float
        rx = rad * cos(ang); rz = rad * sin(ang)
        call clear_camera_pockets(rx, rz, 4.5_c_float)
        g_boulders(i)%x = rx; g_boulders(i)%z = rz
        g_boulders(i)%radius = 1.40_c_float + rng_val(151, i) * 0.90_c_float
        g_boulders(i)%base_y = seabed_height(rx, rz) - 0.25_c_float
        g_boulders(i)%y      = g_boulders(i)%base_y
        g_boulders(i)%spin   = 0.0_c_float
      else if (i <= 6) then
        rx = merge(15.5_c_float, 20.5_c_float, i == 5)
        rz = merge(-1.5_c_float,  5.5_c_float, i == 5)
        g_boulders(i)%x = rx; g_boulders(i)%z = rz
        g_boulders(i)%radius = 3.20_c_float
        g_boulders(i)%base_y = seabed_height(rx, rz) + 1.2_c_float
        g_boulders(i)%y      = g_boulders(i)%base_y
        g_boulders(i)%spin   = 0.0_c_float
      else
        rx = -5.5_c_float + (rng_val(157, i) - 0.5_c_float) * 20.0_c_float
        rz = -2.0_c_float + rng_val(163, i) * 11.0_c_float
        g_boulders(i)%x = rx; g_boulders(i)%z = rz
        g_boulders(i)%radius = 0.55_c_float + rng_val(167, i) * 0.45_c_float
        g_boulders(i)%base_y = 2.0_c_float + rng_val(173, i) * 4.8_c_float
        g_boulders(i)%y      = g_boulders(i)%base_y
        g_boulders(i)%spin   = (rng_val(179, i) - 0.5_c_float) * 0.16_c_float
      end if
      g_boulders(i)%rot_x = rng_val(181, i) * 6.2831853_c_float
      g_boulders(i)%rot_y = rng_val(191, i) * 6.2831853_c_float
      g_boulders(i)%phase = rng_val(193, i) * 6.2831853_c_float
    end do

    ! 3 Ocean Manta Rays gliding cleanly well above Shipwreck & camera transit lanes
    g_mantas(1) = uw_manta_t( 4.0_c_float,  4.2_c_float,-20.0_c_float, 11.5_c_float, 9.0_c_float, 0.28_c_float, 0.2_c_float, 1.35_c_float, 0.0_c_float,0.0_c_float,0.0_c_float,0.0_c_float)
    g_mantas(2) = uw_manta_t(14.5_c_float,  7.2_c_float,  4.0_c_float, 10.5_c_float, 9.5_c_float, 0.24_c_float, 3.8_c_float, 1.28_c_float, 0.0_c_float,0.0_c_float,0.0_c_float,0.0_c_float)
    g_mantas(3) = uw_manta_t(-5.0_c_float,  6.2_c_float, 12.0_c_float, 10.5_c_float,10.0_c_float, 0.26_c_float, 4.1_c_float, 1.22_c_float, 0.0_c_float,0.0_c_float,0.0_c_float,0.0_c_float)

    ! Schooling Fish
    do i = 1, NUM_FISH_TOTAL
      g_fish(i)%species = merge(1, 2, i <= NUM_FISH_SMALL)
      ang = rng_val(211, i) * 6.2831853_c_float
      if (i <= 34) then
        rad = 5.0_c_float + rng_val(223, i) * 10.0_c_float
        g_fish(i)%x = HUB_FLUKE_X + rad * cos(ang)
        g_fish(i)%z = HUB_FLUKE_Z + rad * sin(ang)
        g_fish(i)%y = -3.6_c_float + rng_val(227, i) * 5.0_c_float
        g_fish(i)%r = 216; g_fish(i)%g = 198; g_fish(i)%b = 148
      else
        rad = 3.5_c_float + rng_val(229, i) * 8.0_c_float
        g_fish(i)%x = HUB_GROTTO_X + rad * cos(ang)
        g_fish(i)%z = 26.0_c_float + rad * sin(ang) * 0.7_c_float
        g_fish(i)%y = -4.2_c_float + rng_val(233, i) * 4.5_c_float
        g_fish(i)%r = 166; g_fish(i)%g = 186; g_fish(i)%b = 242
      end if
      g_fish(i)%vx = -sin(ang) * 3.2_c_float
      g_fish(i)%vy = (rng_val(239, i) - 0.5_c_float) * 0.5_c_float
      g_fish(i)%vz =  cos(ang) * 3.2_c_float
      g_fish(i)%scale = merge(1.05_c_float, 1.38_c_float, g_fish(i)%species == 1)
      g_fish(i)%phase = rng_val(241, i) * 6.2831853_c_float
    end do

    ! Sunlit God Rays clustered cleanly over hero zones
    do i = 1, NUM_GODRAYS
      if (i <= 5) then
        rx = -13.5_c_float + (rng_val(251, i) - 0.5_c_float) * 9.0_c_float
        rz = -21.5_c_float + (rng_val(257, i) - 0.5_c_float) * 9.0_c_float
      else if (i <= 9) then
        rx = HUB_SHIP_X + (rng_val(263, i) - 0.5_c_float) * 10.0_c_float
        rz = HUB_SHIP_Z + (rng_val(269, i) - 0.5_c_float) * 10.0_c_float
      else if (i <= 14) then
        rx = -2.0_c_float + (rng_val(271, i) - 0.5_c_float) * 14.0_c_float
        rz =  12.0_c_float + (rng_val(277, i) - 0.5_c_float) * 9.0_c_float
      else
        rx = HUB_GROTTO_X + (rng_val(281, i) - 0.5_c_float) * 9.0_c_float
        rz = 30.0_c_float + (rng_val(283, i) - 0.5_c_float) * 8.0_c_float
      end if
      g_godrays(i)%x = rx; g_godrays(i)%y = 22.8_c_float; g_godrays(i)%z = rz
      g_godrays(i)%width  = 2.5_c_float + rng_val(293, i) * 2.0_c_float
      g_godrays(i)%height = 29.0_c_float + rng_val(307, i) * 5.0_c_float
      g_godrays(i)%tilt   = 0.34_c_float + rng_val(311, i) * 0.14_c_float
      g_godrays(i)%alpha  = 0.24_c_float + rng_val(313, i) * 0.16_c_float
      g_godrays(i)%phase  = rng_val(317, i) * 6.2831853_c_float
      g_godrays(i)%layer  = mod(i, 2) + 1
    end do

    ! Emerald-gold plankton sparkles (kelp cathedral + reef) & magenta grotto shimmer
    do i = 1, NUM_PLANKTON
      if (i <= 120) then
        ang = rng_val(331, i) * 6.2831853_c_float; rad = rng_val(337, i) * 26.0_c_float
        g_plankton(i)%x = rad * cos(ang) - 6.0_c_float
        g_plankton(i)%z = rad * sin(ang) - 6.0_c_float
        g_plankton(i)%y = -7.5_c_float + rng_val(347, i) * 22.0_c_float
        g_plankton(i)%r = 222; g_plankton(i)%g = 236; g_plankton(i)%b = 148
      else
        g_plankton(i)%x = HUB_GROTTO_X + (rng_val(349, i) - 0.5_c_float) * 18.0_c_float
        g_plankton(i)%z = 21.0_c_float + rng_val(353, i) * 18.0_c_float
        g_plankton(i)%y = -7.2_c_float + rng_val(359, i) * 8.0_c_float
        g_plankton(i)%r = 236; g_plankton(i)%g = 128; g_plankton(i)%b = 220
      end if
      g_plankton(i)%size  = 0.10_c_float + rng_val(367, i) * 0.12_c_float
      g_plankton(i)%speed = 0.6_c_float + rng_val(373, i) * 0.9_c_float
      g_plankton(i)%phase = rng_val(379, i) * 6.2831853_c_float
      g_plankton(i)%a     = 76 + nint(rng_val(383, i) * 42.0_c_float)
    end do

    do i = 1, NUM_BUBBLES
      select case (mod(i, 3))
        case (0); rx = HUB_FLUKE_X + (rng_val(401, i) - 0.5_c_float) * 8.0_c_float; rz = HUB_FLUKE_Z + (rng_val(409, i) - 0.5_c_float) * 8.0_c_float
        case (1); rx = -12.5_c_float + (rng_val(401, i) - 0.5_c_float) * 9.0_c_float; rz = -20.5_c_float + (rng_val(409, i) - 0.5_c_float) * 9.0_c_float
        case default; rx = HUB_SHIP_X + (rng_val(401, i) - 0.5_c_float) * 8.0_c_float; rz = HUB_SHIP_Z + (rng_val(409, i) - 0.5_c_float) * 8.0_c_float
      end select
      g_bubbles(i)%x = rx; g_bubbles(i)%z = rz
      g_bubbles(i)%y = seabed_height(rx, rz) + rng_val(419, i) * 21.0_c_float
      g_bubbles(i)%size  = 0.12_c_float + rng_val(421, i) * 0.16_c_float
      g_bubbles(i)%speed = 1.6_c_float + rng_val(431, i) * 1.4_c_float
      g_bubbles(i)%phase = rng_val(433, i) * 6.2831853_c_float
      g_bubbles(i)%r = 196; g_bubbles(i)%g = 238; g_bubbles(i)%b = 248
      g_bubbles(i)%a = 58 + nint(rng_val(439, i) * 32.0_c_float)
    end do

    do i = 1, NUM_BLOOM_SOURCES
      if (i <= 10) then
        g_blooms(i)%x = g_crags(11 + i)%x
        g_blooms(i)%z = g_crags(11 + i)%z
        g_blooms(i)%y = g_crags(11 + i)%y + 0.7_c_float
        g_blooms(i)%r = 228; g_blooms(i)%g = 104; g_blooms(i)%b = 204
      else
        g_blooms(i)%x = g_corals(i - 10)%x
        g_blooms(i)%z = g_corals(i - 10)%z
        g_blooms(i)%y = g_corals(i - 10)%y + 1.1_c_float
        g_blooms(i)%r = 128; g_blooms(i)%g = 220; g_blooms(i)%b = 224
      end if
      g_blooms(i)%size  = 1.25_c_float + rng_val(443, i) * 0.75_c_float
      g_blooms(i)%phase = rng_val(449, i) * 6.2831853_c_float
      g_blooms(i)%a     = 28
    end do
  end subroutine uw_sim_init

  subroutine uw_sim_step(t_sec, dt_in, manual_mode)
    real(c_float), intent(in) :: t_sec, dt_in
    logical, intent(inout) :: manual_mode
    real(c_float) :: dt, ang, dx, dy, dz, d2, sx, sy, sz, ax, ay, az, cx, cy, cz, spd
    real(c_float) :: goal_x, goal_z, y_floor
    integer(c_int64_t) :: t0, t1, rate_hz
    integer :: i, j, n_near

    dt = min(0.1_c_float, max(0.001_c_float, dt_in))
    call uw_sim_handle_pad(dt, manual_mode)
    if (.not. manual_mode) call uw_sim_set_scripted_camera(t_sec)

    rate_hz = max(1_c_int64_t, ps2_timer_hz())
    t0 = ps2_timer_ticks()

    do i = 7, NUM_BOULDERS
      ang = t_sec * 0.55_c_float + g_boulders(i)%phase
      g_boulders(i)%y = g_boulders(i)%base_y + 0.32_c_float * sin(ang)
      g_boulders(i)%rot_y = g_boulders(i)%rot_y + g_boulders(i)%spin * dt
    end do

    do i = 1, NUM_MANTAS
      ang = t_sec * g_mantas(i)%speed + g_mantas(i)%phase
      g_mantas(i)%x = g_mantas(i)%cx + g_mantas(i)%rx * cos(ang)
      g_mantas(i)%z = g_mantas(i)%cz + g_mantas(i)%rz * sin(ang)
      g_mantas(i)%y = g_mantas(i)%cy + 0.95_c_float * sin(ang * 1.4_c_float)
      g_mantas(i)%yaw = atan2(-g_mantas(i)%rx * sin(ang), g_mantas(i)%rz * cos(ang))
    end do

    do i = 1, NUM_FISH_TOTAL
      sx = 0.0_c_float; sy = 0.0_c_float; sz = 0.0_c_float
      ax = 0.0_c_float; ay = 0.0_c_float; az = 0.0_c_float
      cx = 0.0_c_float; cy = 0.0_c_float; cz = 0.0_c_float
      n_near = 0
      do j = 1, NUM_FISH_TOTAL
        if (i == j) cycle
        dx = g_fish(i)%x - g_fish(j)%x; dy = g_fish(i)%y - g_fish(j)%y; dz = g_fish(i)%z - g_fish(j)%z
        d2 = dx*dx + dy*dy + dz*dz
        if (d2 < 9.0_c_float .and. d2 > 1.0e-4_c_float) then
          sx = sx + dx / d2; sy = sy + dy / d2; sz = sz + dz / d2
        end if
        if (d2 < 38.0_c_float .and. g_fish(i)%species == g_fish(j)%species) then
          n_near = n_near + 1
          ax = ax + g_fish(j)%vx; ay = ay + g_fish(j)%vy; az = az + g_fish(j)%vz
          cx = cx + g_fish(j)%x;  cy = cy + g_fish(j)%y;  cz = cz + g_fish(j)%z
        end if
      end do

      goal_x = merge(HUB_FLUKE_X, HUB_GROTTO_X, i <= 34)
      goal_z = merge(HUB_FLUKE_Z, 26.5_c_float, i <= 34)
      if (n_near > 0) then
        ax = ax / real(n_near, c_float) - g_fish(i)%vx
        ay = ay / real(n_near, c_float) - g_fish(i)%vy
        az = az / real(n_near, c_float) - g_fish(i)%vz
        cx = cx / real(n_near, c_float) - g_fish(i)%x
        cy = cy / real(n_near, c_float) - g_fish(i)%y
        cz = cz / real(n_near, c_float) - g_fish(i)%z
      end if

      dx = goal_x - g_fish(i)%x; dz = goal_z - g_fish(i)%z
      g_fish(i)%vx = g_fish(i)%vx + (sx * 2.6_c_float + ax * 0.7_c_float + cx * 0.35_c_float + dx * 0.16_c_float - dz * 0.24_c_float) * dt
      g_fish(i)%vy = g_fish(i)%vy + (sy * 2.2_c_float + ay * 0.7_c_float + cy * 0.35_c_float + (-2.5_c_float - g_fish(i)%y) * 0.35_c_float) * dt
      g_fish(i)%vz = g_fish(i)%vz + (sz * 2.6_c_float + az * 0.7_c_float + cz * 0.35_c_float + dz * 0.16_c_float + dx * 0.24_c_float) * dt

      spd = sqrt(g_fish(i)%vx**2 + g_fish(i)%vy**2 + g_fish(i)%vz**2)
      if (spd > 6.2_c_float) then
        g_fish(i)%vx = g_fish(i)%vx * (6.2_c_float / spd)
        g_fish(i)%vy = g_fish(i)%vy * (6.2_c_float / spd)
        g_fish(i)%vz = g_fish(i)%vz * (6.2_c_float / spd)
      else if (spd < 2.2_c_float .and. spd > 1.0e-4_c_float) then
        g_fish(i)%vx = g_fish(i)%vx * (2.2_c_float / spd)
        g_fish(i)%vy = g_fish(i)%vy * (2.2_c_float / spd)
        g_fish(i)%vz = g_fish(i)%vz * (2.2_c_float / spd)
      end if

      g_fish(i)%x = g_fish(i)%x + g_fish(i)%vx * dt
      g_fish(i)%y = g_fish(i)%y + g_fish(i)%vy * dt
      g_fish(i)%z = g_fish(i)%z + g_fish(i)%vz * dt

      do j = 1, i - 1
        dx = g_fish(i)%x - g_fish(j)%x; dy = g_fish(i)%y - g_fish(j)%y; dz = g_fish(i)%z - g_fish(j)%z
        d2 = dx*dx + dy*dy + dz*dz
        if (d2 < 1.82_c_float .and. d2 > 1.0e-5_c_float) then
          spd = sqrt(d2)
          ang = (1.35_c_float - spd) * 0.5_c_float / spd
          g_fish(i)%x = g_fish(i)%x + dx * ang; g_fish(i)%y = g_fish(i)%y + dy * ang; g_fish(i)%z = g_fish(i)%z + dz * ang
          g_fish(j)%x = g_fish(j)%x - dx * ang; g_fish(j)%y = g_fish(j)%y - dy * ang; g_fish(j)%z = g_fish(j)%z - dz * ang
        end if
      end do

      dx = g_fish(i)%x - HUB_FLUKE_X; dz = g_fish(i)%z - HUB_FLUKE_Z
      d2 = dx*dx + dz*dz
      if (d2 < 46.0_c_float .and. g_fish(i)%y < 5.5_c_float) then
        spd = max(0.2_c_float, sqrt(d2))
        g_fish(i)%x = HUB_FLUKE_X + (dx / spd) * 6.8_c_float
        g_fish(i)%z = HUB_FLUKE_Z + (dz / spd) * 6.8_c_float
      end if

      y_floor = seabed_height(g_fish(i)%x, g_fish(i)%z) + 1.1_c_float
      if (g_fish(i)%y < y_floor) then
        g_fish(i)%y = y_floor; g_fish(i)%vy = abs(g_fish(i)%vy) + 0.4_c_float
      else if (g_fish(i)%y > 14.0_c_float) then
        g_fish(i)%y = 14.0_c_float; g_fish(i)%vy = -abs(g_fish(i)%vy)
      end if
    end do

    do i = 1, NUM_PLANKTON
      ang = t_sec * g_plankton(i)%speed + g_plankton(i)%phase
      g_plankton(i)%x = g_plankton(i)%x + 0.30_c_float * sin(ang) * dt
      g_plankton(i)%y = g_plankton(i)%y + 0.24_c_float * (cos(ang * 0.7_c_float) + 0.35_c_float) * dt
      g_plankton(i)%z = g_plankton(i)%z + 0.30_c_float * cos(ang * 1.1_c_float) * dt
      if (g_plankton(i)%y > 20.0_c_float) g_plankton(i)%y = -7.5_c_float
    end do

    do i = 1, NUM_BUBBLES
      g_bubbles(i)%y = g_bubbles(i)%y + g_bubbles(i)%speed * dt
      g_bubbles(i)%x = g_bubbles(i)%x + 0.18_c_float * sin(t_sec * 2.4_c_float + g_bubbles(i)%phase) * dt
      if (g_bubbles(i)%y > 22.0_c_float) then
        g_bubbles(i)%y = seabed_height(g_bubbles(i)%x, g_bubbles(i)%z) + 0.3_c_float
      end if
    end do

    t1 = ps2_timer_ticks()
    g_last_part_ms = real(t1 - t0, c_float) * 1000.0_c_float / real(rate_hz, c_float)
  end subroutine uw_sim_step

end module uw_sim
