# Filtered Upstream `gfortran.dg` Results

- Attempted: 95 standalone single-file tests (`60` max compile, `35` max run, `--hostfs=False`)
- Passed: 95 | Failed: 0 | Sampled Excluded/XFAIL Categories: 30

## Attempted Tests

| Test | Kind | Result | Notes |
|------|------|--------|-------|
| `20231103-1.f90` | compile | PASS | compiled cleanly |
| `ISO_Fortran_binding_14.f90` | run | PASS | HW exit 0 |
| `ISO_Fortran_binding_19.f90` | run | PASS | HW exit 0 |
| `PR100029.f90` | run | PASS | HW exit 0 |
| `PR100040.f90` | run | PASS | HW exit 0 |
| `PR100094.f90` | run | PASS | HW exit 0 |
| `PR100103.f90` | run | PASS | HW exit 0 |
| `PR100120.f90` | run | PASS | HW exit 0 |
| `PR100132.f90` | run | PASS | HW exit 0 |
| `PR100136.f90` | run | PASS | HW exit 2 (expected shouldfail) |
| `PR100245.f90` | run | PASS | HW exit 0 |
| `PR113061.f90` | compile | PASS | compiled cleanly |
| `PR19754_2.f90` | run | PASS | HW exit 0 |
| `PR37039.f90` | compile | PASS | compiled cleanly |
| `PR49268.f90` | run | PASS | HW exit 0 |
| `PR85868A.f90` | run | PASS | HW exit 0 |
| `PR93308.f90` | run | PASS | HW exit 0 |
| `PR93963.f90` | run | PASS | HW exit 0 |
| `PR94022.f90` | run | PASS | HW exit 0 |
| `PR94289.f90` | run | PASS | HW exit 0 |
| `PR95196.f90` | run | PASS | HW exit 0 |
| `PR95214.f90` | run | PASS | HW exit 0 |
| `PR95331.f90` | run | PASS | HW exit 0 |
| `PR95352.f90` | compile | PASS | compiled cleanly |
| `PR96726.f90` | run | PASS | HW exit 0 |
| `PR96727.f90` | run | PASS | HW exit 0 |
| `PR96728.f90` | run | PASS | HW exit 0 |
| `PR97046.f90` | run | PASS | HW exit 0 |
| `abort_shouldfail.f90` | run | PASS | HW exit 134 (expected shouldfail) |
| `access_spec_1.f90` | compile | PASS | compiled cleanly |
| `achar_1.f90` | run | PASS | HW exit 0 |
| `achar_4.f90` | run | PASS | HW exit 0 |
| `actual_array_constructor_1.f90` | run | PASS | HW exit 0 |
| `actual_array_constructor_2.f90` | run | PASS | HW exit 0 |
| `actual_array_constructor_3.f90` | run | PASS | HW exit 0 |
| `actual_array_interface_2.f90` | compile | PASS | compiled cleanly |
| `actual_array_result_1.f90` | run | PASS | HW exit 0 |
| `actual_array_subref.f90` | run | PASS | HW exit 0 |
| `actual_array_substr_1.f90` | run | PASS | HW exit 0 |
| `actual_array_substr_2.f90` | run | PASS | HW exit 0 |
| `actual_array_substr_3.f90` | compile | PASS | compiled cleanly |
| `actual_pointer_function_1.f90` | run | PASS | HW exit 0 |
| `aliasing_dummy_2.f90` | compile | PASS | compiled cleanly |
| `aliasing_dummy_3.f90` | compile | PASS | compiled cleanly |
| `alloc_alloc_expr_2.f90` | compile | PASS | compiled cleanly |
| `alloc_comp_basics_3.f90` | compile | PASS | compiled cleanly |
| `alloc_comp_basics_4.f90` | compile | PASS | compiled cleanly |
| `alloc_comp_basics_7.f90` | compile | PASS | compiled cleanly |
| `alloc_comp_initializer_3.f90` | compile | PASS | compiled cleanly |
| `allocatable_length.f90` | compile | PASS | compiled cleanly |
| `allocatable_module_1.f90` | compile | PASS | compiled cleanly |
| `allocate_alloc_opt_12.f90` | compile | PASS | compiled cleanly |
| `allocate_alloc_opt_13.f90` | compile | PASS | compiled cleanly |
| `allocate_alloc_opt_7.f90` | compile | PASS | compiled cleanly |
| `allocate_class_4.f90` | compile | PASS | compiled cleanly |
| `allocate_derived_2.f90` | compile | PASS | compiled cleanly |
| `allocate_derived_3.f90` | compile | PASS | compiled cleanly |
| `allocate_derived_4.f90` | compile | PASS | compiled cleanly |
| `allocate_with_source_3.f90` | compile | PASS | compiled cleanly |
| `allocate_with_source_33.f90` | compile | PASS | compiled cleanly |
| `allocate_with_typespec_1.f90` | compile | PASS | compiled cleanly |
| `allocate_with_typespec_6.f90` | compile | PASS | compiled cleanly |
| `altreturn_1.f90` | compile | PASS | compiled cleanly |
| `altreturn_4.f90` | compile | PASS | compiled cleanly |
| `altreturn_6.f90` | compile | PASS | compiled cleanly |
| `altreturn_7.f90` | compile | PASS | compiled cleanly |
| `altreturn_8.f90` | compile | PASS | compiled cleanly |
| `altreturn_9_1.f90` | compile | PASS | compiled cleanly |
| `ambiguous_reference_2.f90` | compile | PASS | compiled cleanly |
| `any_loc.f90` | compile | PASS | compiled cleanly |
| `argument_checking_12.f90` | compile | PASS | compiled cleanly |
| `argument_checking_17.f90` | compile | PASS | compiled cleanly |
| `array_4.f90` | compile | PASS | compiled cleanly |
| `array_constructor_20.f90` | compile | PASS | compiled cleanly |
| `array_constructor_21.f90` | compile | PASS | compiled cleanly |
| `array_constructor_33.f90` | compile | PASS | compiled cleanly |
| `array_constructor_34.f90` | compile | PASS | compiled cleanly |
| `array_constructor_35.f90` | compile | PASS | compiled cleanly |
| `array_constructor_51.f90` | compile | PASS | compiled cleanly |
| `array_constructor_56.f90` | compile | PASS | compiled cleanly |
| `array_function_3.f90` | compile | PASS | compiled cleanly |
| `array_function_4.f90` | compile | PASS | compiled cleanly |
| `array_simplify_1.f90` | compile | PASS | compiled cleanly |
| `assignment_3.f90` | compile | PASS | compiled cleanly |
| `associate_10.f90` | compile | PASS | compiled cleanly |
| `associate_14.f90` | compile | PASS | compiled cleanly |
| `associate_16.f90` | compile | PASS | compiled cleanly |
| `associate_29.f90` | compile | PASS | compiled cleanly |
| `associate_44.f90` | compile | PASS | compiled cleanly |
| `associate_52.f90` | compile | PASS | compiled cleanly |
| `associate_57.f90` | compile | PASS | compiled cleanly |
| `associate_73.f90` | compile | PASS | compiled cleanly |
| `associated_target_8.f90` | compile | PASS | compiled cleanly |
| `assumed_charlen_arg_2.f90` | compile | PASS | compiled cleanly |
| `assumed_charlen_function_2.f90` | compile | PASS | compiled cleanly |

## Representative XFAIL / Filtered Upstream Tests (with Reasons)

| Test | Kind | Reason Excluded / XFAIL |
|------|------|-------------------------|
| `20231103-2.f90` | compile | Formatted external stdout/unit WRITE disabled when HOSTFS=0 |
| `ISO_Fortran_binding_1.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_10.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_11.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_12.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_13.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_15.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_16.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_17.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_18.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_3.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_4.f90` | run | Formatted external stdout/unit WRITE disabled when HOSTFS=0 |
| `ISO_Fortran_binding_5.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_6.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_7.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_8.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `ISO_Fortran_binding_9.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `PR100097.f90` | run | unsupported dejagnu dg-options flag (OpenMP/Coarray/LTO/host-arch/dump) |
| `PR100098.f90` | run | unsupported dejagnu dg-options flag (OpenMP/Coarray/LTO/host-arch/dump) |
| `PR10018.f90` | compile | diagnostic-checking dejagnu test (dg-error/dg-warning) |
| `PR100906.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `PR100911.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `PR100914.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `PR100915.f90` | run | multi-file dg-additional-sources harness not used in single-file runner |
| `PR105658.f90` | compile | diagnostic-checking dejagnu test (dg-error/dg-warning) |
| `PR19754_1.f90` | compile | diagnostic-checking dejagnu test (dg-error/dg-warning) |
| `PR40660.f90` | compile | unsupported dejagnu dg-options flag (OpenMP/Coarray/LTO/host-arch/dump) |
| `PR82376.f90` | compile | unsupported dejagnu dg-options flag (OpenMP/Coarray/LTO/host-arch/dump) |
| `PR90350.f90` | compile | Formatted external stdout/unit WRITE disabled when HOSTFS=0 |
| `PR94104a.f90` | compile | diagnostic-checking dejagnu test (dg-error/dg-warning) |
