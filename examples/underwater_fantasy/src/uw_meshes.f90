!! Facade module aggregating environment, landmark, and marine life meshes.
module uw_meshes
  use, intrinsic :: iso_c_binding
  use uw_mesh_geom
  use uw_mesh_env
  use uw_mesh_landmarks
  use uw_mesh_creatures
  implicit none
  public

contains

  integer(c_size_t) function uw_geom_pool_bytes() result(bytes)
    bytes = g_geom_pool_bytes
  end function uw_geom_pool_bytes

  subroutine uw_meshes_init()
    call uw_build_environment_meshes()
    call uw_build_landmark_meshes()
    call uw_build_creature_meshes()
  end subroutine uw_meshes_init

end module uw_meshes
