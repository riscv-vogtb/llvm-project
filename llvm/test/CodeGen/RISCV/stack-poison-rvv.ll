; Tests -riscv-stack-poison on frames that contain a scalable RVV section.
;
; The RVV section lies between SP and the scalar locals, and its size scales
; with vlenb. SP is thus not a usable base. With a frame pointer the bottom of
; the scalar locals is at a constant offset below FP, and the poison starts
; there. Without one the function is skipped.
;
; RUN: llc -mtriple=riscv64 -mattr=+v -verify-machineinstrs < %s \
; RUN:   | FileCheck %s -check-prefix=OFF
; RUN: llc -mtriple=riscv64 -mattr=+v -verify-machineinstrs -riscv-stack-poison \
; RUN:     < %s | FileCheck %s

; OFF-NOT: mpoison

declare void @use(ptr)
declare <vscale x 8 x i32> @llvm.riscv.vle.nxv8i32.i64(<vscale x 8 x i32>, ptr, i64)
declare void @sink_vec(<vscale x 8 x i32>)

; A vector value live across a call forces an RVV spill slot into the frame,
; next to the scalar array. With a frame pointer the poison uses s0, not sp.
; The frame is 64 bytes, with 16 bytes of callee-saved registers. The locals
; thus start at s0-64 and are 48 bytes long. The "addi a0, s0, -64" for %fixed
; further down shows that the base is correct.
define void @rvv_with_fp(ptr %p, i64 %n) nounwind "frame-pointer"="all" {
; CHECK-LABEL: rvv_with_fp:
; CHECK:         sub sp, sp, {{[a-z][0-9]+}}
; CHECK-NEXT:    addi [[ADDR:[a-z][0-9]+]], s0, -64
; CHECK-NEXT:    li [[LEN:[a-z][0-9]+]], 48
; CHECK-NEXT:    mpoison [[ADDR]], [[LEN]]
; CHECK-NOT:     mpoison
  %fixed = alloca [8 x i32]
  %a = call <vscale x 8 x i32> @llvm.riscv.vle.nxv8i32.i64(<vscale x 8 x i32> poison, ptr %p, i64 %n)
  call void @use(ptr %fixed)
  call void @sink_vec(<vscale x 8 x i32> %a)
  ret void
}

; Without a frame pointer no register is at a constant offset from the scalar
; locals. The function is thus skipped.
define void @rvv_no_fp(ptr %p, i64 %n) nounwind {
; CHECK-LABEL: rvv_no_fp:
; CHECK-NOT:     mpoison
; CHECK:         ret
  %fixed = alloca [8 x i32]
  %a = call <vscale x 8 x i32> @llvm.riscv.vle.nxv8i32.i64(<vscale x 8 x i32> poison, ptr %p, i64 %n)
  call void @use(ptr %fixed)
  call void @sink_vec(<vscale x 8 x i32> %a)
  ret void
}

; A scalable alloca forces stack realignment. This opens a gap below the
; callee-saved area that the FP relative offset cannot account for. Skipped.
define void @rvv_alloca_realigned() nounwind "frame-pointer"="all" {
; CHECK-LABEL: rvv_alloca_realigned:
; CHECK-NOT:     mpoison
; CHECK:         ret
  %fixed = alloca [8 x i32]
  %v = alloca <vscale x 8 x i32>
  call void @use(ptr %fixed)
  call void @use(ptr %v)
  ret void
}
