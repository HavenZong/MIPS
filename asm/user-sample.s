    .set noreorder
    .text
    .align 2
    .globl __start
    .ent __start
__start:
    ori     $t0, $zero, 1
    ori     $t1, $zero, 1
    xor     $v0, $v0, $v0
    ori     $v1, $zero, 8
    lui     $a0, 0x8040

1:
    addu    $t2, $t0, $t1
    ori     $t0, $t1, 0
    ori     $t1, $t2, 0
    sw      $t1, 0($a0)
    addiu   $a0, $a0, 4
    addiu   $v0, $v0, 1
    bne     $v0, $v1, 1b
    ori     $zero, $zero, 0

    jr      $ra
    ori     $zero, $zero, 0
    nop
    .end __start
