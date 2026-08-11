//===-- RISCVInstrInfoCustom.td -------------------------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file describes Custom Instructions used for a Thesis on RISC-V Extensions
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Operand definitions.
//===----------------------------------------------------------------------===//


//===----------------------------------------------------------------------===//
// Instruction formats
//===----------------------------------------------------------------------===//


//===----------------------------------------------------------------------===//
// Instructions
//===----------------------------------------------------------------------===//

// Fuer alle drei Instruktionen unten: mayLoad/mayStore beschreiben den
// gast Speicher. Der Shadow liegt ausserhalb des Gast-Adressraums,
// also ist beides 0. hasSideEffects stellt Schutz vor Umsortieren sicher.

def MPOISON : RVInstR<0b0000000, 0b000, OPC_CUSTOM_0,
                      (outs), (ins GPR:$rs1, GPR:$rs2),
                      "mpoison", "$rs1, $rs2"> {
  let rd = 0;              // kein Zielregister, Feld fest verdrahten
  let hasSideEffects = 1;  // nie wegoptimieren oder umordnen
  let mayLoad  = 0;
  let mayStore = 0;
}

def MUNPOISON : RVInstR<0b0000000, 0b001, OPC_CUSTOM_0,
                      (outs), (ins GPR:$rs1, GPR:$rs2),
                      "munpoison", "$rs1, $rs2"> {
  let rd = 0;              // kein Zielregister, Feld fest verdrahten
  let hasSideEffects = 1;  // nie wegoptimieren oder umordnen
  let mayLoad  = 0;
  let mayStore = 0;
}

def MCHECKPOISON : RVInstR<0b0000000, 0b010, OPC_CUSTOM_0,
                      (outs GPR:$rd), (ins GPR:$rs1, GPR:$rs2),
                      "mcheckpoison", "$rd, $rs1, $rs2"> {
  let hasSideEffects = 1;  // nie wegoptimieren oder umordnen
  let mayLoad  = 0;
  let mayStore = 0;
}
