# Auditoría de Smart Contracts

Revisión de seguridad de 7 contratos Solidity intencionadamente vulnerables, con tests de explotación escritos en Foundry.

---

## Estructura

```
.
├── 04_RefundManager.sol        # Gestión de reembolsos individuales
├── 05_OfficeTreasury.sol       # Tesorería con límite diario
├── 06_ProjectEscrow.sol        # Financiación colectiva con escrow
├── 07_LoyaltyGiftShop.sol      # Programa de puntos de fidelidad
├── 08_ScholarshipFund.sol      # Fondo de beca con objetivo
├── 09_GroupGiftRefunds.sol     # Regalo grupal con devoluciones
├── 10_TeamWallet.sol           # Cartera de equipo con proveedores
├── auditoria_seguridad.md      # Informe completo de auditoría
└── foundry-audit/              # Proyecto Foundry con tests de explotación
    ├── foundry.toml
    ├── src/                    # Copia de los contratos fuente
    └── test/                   # Tests PoC por vulnerabilidad
```

## Hallazgos (resumen)

| Severidad | Nº |
|---|---|
| 🔴 Crítico | 3 |
| 🟠 Alto    | 4 |
| 🟡 Medio   | 3 |
| 🟢 Bajo    | 3 |

Ver [`auditoria_seguridad.md`](./auditoria_seguridad.md) para el detalle completo.

---

## Tests con Foundry

### Requisitos
- [Foundry](https://book.getfoundry.sh/getting-started/installation) instalado

### Instalación de dependencias
```bash
cd foundry-audit
forge install foundry-rs/forge-std
```

### Ejecutar todos los tests
```bash
cd foundry-audit
forge test -vv
```

### Ejecutar un test concreto con trazas completas
```bash
forge test --match-test test_reentrancy_cancelSupport_drainsMoreThanDeposited -vvvv
```

### Resultado esperado
```
Ran 7 test suites: 20 tests passed, 0 failed
```
Todos los tests pasan porque **demuestran que las vulnerabilidades son explotables** en el código original.

---

## Hashes SHA-256 de los contratos fuente

| Fichero | SHA-256 |
|---|---|
| 04_RefundManager.sol | `3dca55656f65978dee0eda6332457c67d2ff08e526ce68a8866964c7b29fb332` |
| 05_OfficeTreasury.sol | `5c8a1301fbd508befaad81cd4f62f13c1ddb78bf40f70ce2cebf36a1093221f8` |
| 06_ProjectEscrow.sol | `17cc444d51cc9514f7c612ca4407fb54e65f03432e129c5808bd1bca4c0e13c9` |
| 07_LoyaltyGiftShop.sol | `2f60873b290eb621b7199de8305488acd0e108b0d5c5c31237f0675c5c8ae353` |
| 08_ScholarshipFund.sol | `00a321e19e8cc0509a4368fc47b9b970fc271667b82c13976db3c2dac77b984e` |
| 09_GroupGiftRefunds.sol | `808825cad5f7d3cfc3f8e57997086cf3e19bc6900fb5b031d9901f09a52982e8` |
| 10_TeamWallet.sol | `d46014d7184f74df08e091ac7826aff83f604b50b5c601f59c014c34e2d867c3` |

---

*Solo con fines educativos.*
