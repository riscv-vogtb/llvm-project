; Tests -riscv-stack-poison. The flag marks the scalar local area of each stack
; frame as uninitialized with the custom MPOISON instruction.
;
; RUN: llc -mtriple=riscv64 -mattr=+experimental-xsfmclic -verify-machineinstrs \
; RUN:     < %s | FileCheck %s -check-prefix=OFF
; RUN: llc -mtriple=riscv32 -mattr=+experimental-xsfmclic -verify-machineinstrs \
; RUN:     -riscv-stack-poison < %s | FileCheck %s -check-prefixes=CHECK,RV32
; RUN: llc -mtriple=riscv64 -mattr=+experimental-xsfmclic -verify-machineinstrs \
; RUN:     -riscv-stack-poison < %s | FileCheck %s -check-prefixes=CHECK,RV64

; Without the flag there is no instrumentation.
; OFF-NOT: mpoison

declare void @use(ptr)
declare void @use_i32(i32)
declare void @sink(i32, i32, i32, i32, i32, i32, i32, i32)
declare void @sink10(i32, i32, i32, i32, i32, i32, i32, i32, i32, i32)

; A leaf has no callee-saved registers, thus the range covers the full frame.
define void @leaf_with_locals() nounwind {
; CHECK-LABEL: leaf_with_locals:
; CHECK:         addi sp, sp, -16
; CHECK-NEXT:    li [[LEN:[a-z][0-9]+]], 16
; CHECK-NEXT:    mpoison sp, [[LEN]]
  %p = alloca i32
  %q = alloca ptr
  store ptr %p, ptr %q
  ret void
}

; A function without a frame has nothing to poison.
define i32 @leaf_no_frame(i32 %a) nounwind {
; CHECK-LABEL: leaf_no_frame:
; CHECK-NOT:     mpoison
; CHECK:         ret
  %r = add i32 %a, 1
  ret i32 %r
}

; The callee-saved slot of ra must stay outside the range. The epilogue reloads
; it, thus a poison there is always a false positive. The frame is 16 bytes on
; both targets. ra uses [12,16) on RV32 and [8,16) on RV64, thus 12 or 8 bytes
; stay.
define void @nonleaf() nounwind {
; CHECK-LABEL: nonleaf:
; CHECK:         addi sp, sp, -16
; RV32-NEXT:     sw ra, 12(sp)
; RV32-NEXT:     li [[LEN:[a-z][0-9]+]], 12
; RV64-NEXT:     sd ra, 8(sp)
; RV64-NEXT:     li [[LEN:[a-z][0-9]+]], 8
; CHECK-NEXT:    mpoison sp, [[LEN]]
  %p = alloca i32
  call void @use(ptr %p)
  ret void
}

; A frame larger than a signed 12-bit immediate splits the SP adjustment in two.
; One mpoison after the final adjustment still covers all locals. The length
; needs lui+addi.
define void @large_frame() nounwind {
; CHECK-LABEL: large_frame:
; CHECK:         addi sp, sp, -2032
; CHECK:         addi sp, sp, -2048
; CHECK-NEXT:    addi sp, sp, -32
; CHECK-NEXT:    lui [[LEN:[a-z][0-9]+]], 1
; RV32-NEXT:     addi [[LEN]], [[LEN]], 12
; RV64-NEXT:     addi [[LEN]], [[LEN]], 8
; CHECK-NEXT:    mpoison sp, [[LEN]]
; CHECK-NOT:     mpoison
  %p = alloca [4096 x i8]
  call void @use(ptr %p)
  ret void
}

; The prologue writes the varargs save area, thus the range excludes it too.
; Only the va_list alloca stays: 12 bytes on RV32, 8 bytes on RV64.
define void @varargs(i32 %n, ...) nounwind {
; CHECK-LABEL: varargs:
; RV32:          li [[LEN:[a-z][0-9]+]], 12
; RV64:          li [[LEN:[a-z][0-9]+]], 8
; CHECK-NEXT:    mpoison sp, [[LEN]]
  %va = alloca ptr
  call void @llvm.va_start(ptr %va)
  %p = va_arg ptr %va, i32
  call void @use_i32(i32 %p)
  call void @llvm.va_end(ptr %va)
  ret void
}

; The scavenger picks the length register. It must not clobber a live argument.
; a0-a7 are all live here, thus it must pick a temporary.
define void @all_args_live(i32 %a, i32 %b, i32 %c, i32 %d, i32 %e, i32 %f,
                           i32 %g, i32 %h) nounwind {
; CHECK-LABEL: all_args_live:
; CHECK:         li [[LEN:t[0-9]+]], {{[0-9]+}}
; CHECK-NEXT:    mpoison sp, [[LEN]]
  %p = alloca i32
  store i32 %a, ptr %p
  call void @sink(i32 %a, i32 %b, i32 %c, i32 %d, i32 %e, i32 %f, i32 %g, i32 %h)
  ret void
}

; Arguments after the eighth go on the stack. The prologue reserves an outgoing
; args area below the locals. The range includes that area, because the caller
; always writes it before the call reads it. The area holds two words, thus the
; range grows from 4 to 12 bytes on RV32 and from 8 to 24 bytes on RV64.
define void @outgoing_args(i32 %x) nounwind {
; CHECK-LABEL: outgoing_args:
; RV32:          li [[LEN:[a-z][0-9]+]], 12
; RV64:          li [[LEN:[a-z][0-9]+]], 24
; CHECK-NEXT:    mpoison sp, [[LEN]]
; CHECK-NOT:     mpoison
  %p = alloca i32
  store i32 %x, ptr %p
  call void @sink10(i32 1, i32 2, i32 3, i32 4, i32 5, i32 6, i32 7, i32 8,
                    i32 9, i32 10)
  call void @use(ptr %p)
  ret void
}

; The realignment runs before the insertion point, and MFI.getStackSize() does
; not count its gap. The locals thus start at the realigned SP, and the range
; stays correct. The range also stops at the bottom of the callee-saved area
; when the gap is zero: the frame is 64 bytes, with ra+s0 at [56,64) on RV32
; and at [48,64) on RV64.
define void @realigned() nounwind {
; CHECK-LABEL: realigned:
; CHECK:         andi sp, sp, -64
; RV32-NEXT:     li [[LEN:[a-z][0-9]+]], 56
; RV64-NEXT:     li [[LEN:[a-z][0-9]+]], 48
; CHECK-NEXT:    mpoison sp, [[LEN]]
; CHECK-NOT:     mpoison
  %p = alloca i32, align 64
  call void @use(ptr %p)
  ret void
}

; The function body allocates variable sized objects later. At the end of the
; prologue SP is thus still the base of the constant sized part. The range
; covers that part, but not the VLA itself.
define void @dynamic_alloca(i32 %n) nounwind {
; CHECK-LABEL: dynamic_alloca:
; RV32:          li [[LEN:[a-z][0-9]+]], 36
; RV64:          li [[LEN:[a-z][0-9]+]], 40
; CHECK-NEXT:    mpoison sp, [[LEN]]
; CHECK-NOT:     mpoison
; CHECK:         sub {{[a-z][0-9]+}}, sp, {{[a-z][0-9]+}}
  %fixed = alloca [8 x i32]
  %p = alloca i8, i32 %n
  call void @use(ptr %fixed)
  call void @use(ptr %p)
  ret void
}

; A plain interrupt handler spills only into the callee-saved area. The range
; already excludes that area, thus no bailout is necessary.
define void @interrupt_handler() nounwind "interrupt"="machine" {
; CHECK-LABEL: interrupt_handler:
; CHECK:         li [[LEN:[a-z][0-9]+]], 16
; CHECK-NEXT:    mpoison sp, [[LEN]]
; CHECK:         mret
  %p = alloca i32
  call void @use(ptr %p)
  ret void
}

; Preemptible SiFive CLIC handlers are the only interrupt kind that we skip.
; emitSiFiveCLICPreemptibleSaves stores mcause/mepc into the local area from
; within the prologue, before the insertion point. A poison after that makes
; the reload in the epilogue fault.
define void @clic_preemptible() nounwind "interrupt"="SiFive-CLIC-preemptible" {
; CHECK-LABEL: clic_preemptible:
; CHECK-NOT:     mpoison
; CHECK:         mret
  %p = alloca i32
  call void @use(ptr %p)
  ret void
}

declare void @llvm.va_start(ptr)
declare void @llvm.va_end(ptr)
