# Informe de Auditoría de Seguridad — Smart Contracts
**Proyecto:** Módulo 3 · Auditoría de Smart Contracts  
**Universidad de Málaga · Curso de Blockchain**  
**Fecha:** 2026-03-29  
**Contratos analizados:** 7 (04–10)  
**Versión Solidity:** ^0.8.20

---

## Resumen Ejecutivo

Se han auditado siete contratos Solidity intencionadamente vulnerables. El análisis identifica **14 hallazgos de seguridad** distribuidos en distintos niveles de severidad. A continuación se presenta un resumen por contrato y el detalle de cada hallazgo.

| Contrato | Crítico | Alto | Medio | Bajo | Total |
|---|---|---|---|---|---|
| 04_RefundManager | 0 | 0 | 1 | 1 | 2 |
| 05_OfficeTreasury | 0 | 1 | 1 | 1 | 3 |
| 06_ProjectEscrow | 1 | 0 | 0 | 1 | 2 |
| 07_LoyaltyGiftShop | 1 | 0 | 0 | 0 | 1 |
| 08_ScholarshipFund | 0 | 1 | 1 | 0 | 2 |
| 09_GroupGiftRefunds | 1 | 1 | 0 | 0 | 2 |
| 10_TeamWallet | 0 | 1 | 0 | 1 | 2 |
| **Total** | **3** | **4** | **3** | **3** | **14** |

---

## Escala de Severidad

| Nivel | Descripción |
|---|---|
| 🔴 **Crítico** | Permite robo de fondos o control total del contrato |
| 🟠 **Alto** | Daño significativo, explotable con cierto esfuerzo |
| 🟡 **Medio** | Comportamiento anómalo, pérdida parcial de activos |
| 🟢 **Bajo** | Malas prácticas o riesgos menores |

---

## Contrato 04 — `RefundManager`

### Descripción
Gestiona reembolsos individuales. El owner configura un importe por usuario y lo procesa.

### Hallazgos

#### [MEDIO] M-04-01 — Fallo silencioso en la transferencia
- **Líneas:** 47–50
- **Descripción:** Si la llamada `call{value: amount}` falla, el contrato no revierte. Simplemente no incrementa `totalPaid`, pero sí ha marcado `processed[user] = true` y `approvedRefunds[user] = 0` en líneas anteriores. El usuario queda marcado como procesado sin haber recibido su dinero, perdiendo definitivamente su reembolso.
- **Código vulnerable:**
```solidity
processed[user] = true;
approvedRefunds[user] = 0;

(bool success, ) = payable(user).call{value: amount}("");
if (success) {
    totalPaid += amount;
}
```
- **Recomendación:** Revertir si `success == false`. Mover la actualización de estado **después** de verificar el resultado de la transferencia, o usar el patrón checks-effects-interactions correctamente:
```solidity
(bool success, ) = payable(user).call{value: amount}("");
require(success, "Transfer failed");
processed[user] = true;
approvedRefunds[user] = 0;
totalPaid += amount;
```

#### [BAJO] B-04-01 — Ausencia de función de retirada de emergencia
- **Descripción:** Si el contrato acumula fondos pero el owner pierde acceso a la wallet, no existe mecanismo para recuperar el ETH atrapado.
- **Recomendación:** Añadir una función `withdraw()` protegida por `onlyOwner` o implementar un mecanismo de rescate.

---

## Contrato 05 — `OfficeTreasury`

### Descripción
Tesorería con límite diario de 1 ether para gastos operativos.

### Hallazgos

#### [ALTO] A-05-01 — Uso de `tx.origin` para autenticación
- **Línea:** 27
- **Descripción:** El modificador `onlyOwner` usa `tx.origin` en lugar de `msg.sender`. Esto hace al contrato vulnerable a ataques de **phishing/delegación**: si el owner (EOA) llama a un contrato malicioso que a su vez llama a `OfficeTreasury`, `tx.origin` seguirá siendo el owner, lo que autoriza la transacción aunque el owner no lo haya pretendido. El atacante puede drenar fondos o cambiar el owner.
- **Código vulnerable:**
```solidity
modifier onlyOwner() {
    require(tx.origin == owner, "Not authorized");
    _;
}
```
- **Recomendación:** Sustituir `tx.origin` por `msg.sender`:
```solidity
modifier onlyOwner() {
    require(msg.sender == owner, "Not authorized");
    _;
}
```

#### [MEDIO] M-05-01 — Límite diario manipulable por el propio owner
- **Líneas:** 33–35
- **Descripción:** `setDailyLimit` no tiene cota máxima. El owner puede subir el límite a `type(uint256).max` y vaciar el contrato de una sola llamada, eliminando la protección que el límite diario intenta proporcionar.
- **Recomendación:** Establecer un techo máximo hardcoded o requiriendo un tiempo de espera (*timelock*) para cambios de límite.

#### [BAJO] B-05-01 — Sin evento en `changeOwner`
- **Líneas:** 37–39
- **Descripción:** El cambio de propietario no emite ningún evento. Esto dificulta la auditoría on-chain y la detección de tomas de control hostiles.
- **Recomendación:** Emitir `emit OwnerChanged(oldOwner, newOwner)`.

---

## Contrato 06 — `ProjectEscrow`

### Descripción
Recaudación para un proyecto. Los participantes pueden retirar mientras está abierta; al cerrarse, el owner se lleva los fondos.

### Hallazgos

#### [CRÍTICO] C-06-01 — Reentrancy en `cancelSupport`
- **Líneas:** 42–51
- **Descripción:** La función `cancelSupport` realiza la transferencia ETH **antes** de actualizar el saldo del usuario (`contributions[msg.sender] = 0`). Un atacante puede desplegar un contrato con una función `receive()` que vuelva a llamar a `cancelSupport` en la misma transacción, drenando múltiples veces los fondos del contrato antes de que el saldo se ponga a cero.
- **Código vulnerable:**
```solidity
function cancelSupport() external {
    require(!fundingFinalized, "Funding closed");
    uint256 amount = contributions[msg.sender];
    require(amount > 0, "Nothing to withdraw");

    (bool ok, ) = payable(msg.sender).call{value: amount}(""); // ← transferencia primero
    require(ok, "Transfer failed");

    contributions[msg.sender] = 0; // ← estado actualizado después (¡TARDE!)
}
```
- **Recomendación:** Aplicar el patrón **Checks-Effects-Interactions**: poner a cero el estado **antes** de la transferencia:
```solidity
function cancelSupport() external {
    require(!fundingFinalized, "Funding closed");
    uint256 amount = contributions[msg.sender];
    require(amount > 0, "Nothing to withdraw");

    contributions[msg.sender] = 0; // ← primero el efecto
    (bool ok, ) = payable(msg.sender).call{value: amount}("");
    require(ok, "Transfer failed");
}
```
  Adicionalmente, considerar usar `ReentrancyGuard` de OpenZeppelin.

#### [BAJO] B-06-01 — Sin eventos en operaciones críticas
- **Descripción:** `supportProject`, `finalizeFunding` y `releaseToOwner` no emiten eventos, dificultando la trazabilidad on-chain.
- **Recomendación:** Añadir eventos `ProjectSupported`, `FundingFinalized`, `FundsReleased`.

---

## Contrato 07 — `LoyaltyGiftShop`

### Descripción
Sistema de puntos de fidelidad. El owner otorga puntos; cualquier usuario puede canjearlos por un regalo.

### Hallazgos

#### [CRÍTICO] C-07-01 — Integer underflow deliberado con `unchecked`
- **Líneas:** 41–43
- **Descripción:** La función `redeemGift` usa un bloque `unchecked` para restar los puntos. Si un usuario llama a `redeemGift` sin tener suficientes puntos (o incluso con `points[msg.sender] == 0`), la resta **desbordará en underflow** silenciosamente, asignando al usuario un saldo de puntos enorme (`type(uint256).max - giftPrice + 1`). A partir de ahí puede canjear regalos indefinidamente.
- **Código vulnerable:**
```solidity
function redeemGift() external {
    unchecked {
        points[msg.sender] -= giftPrice; // ← underflow si saldo < giftPrice
    }
    redeemedGifts[msg.sender] += 1;
}
```
- **Recomendación:** Eliminar el bloque `unchecked` y verificar el saldo previo:
```solidity
function redeemGift() external {
    require(points[msg.sender] >= giftPrice, "Insufficient points");
    points[msg.sender] -= giftPrice;
    redeemedGifts[msg.sender] += 1;
}
```

---

## Contrato 08 — `ScholarshipFund`

### Descripción
Fondo de beca con objetivo y plazo. Si se alcanza el goal, el organizador libera el dinero; si no, los aportantes recuperan su parte.

### Hallazgos

#### [ALTO] A-08-01 — Comprobación de balance exacto bloqueable
- **Línea:** 47
- **Descripción:** `releaseScholarship` exige `address(this).balance == goal` (igualdad estricta). Un atacante puede enviar una fracción mínima de wei al contrato mediante `selfdestruct` o su equivalente moderno (`SENDALL`), haciendo que el balance nunca sea exactamente igual al `goal`. Esto bloquea permanentemente la liberación de la beca aunque la recaudación supere el objetivo.
- **Código vulnerable:**
```solidity
require(address(this).balance == goal, "Goal not reached");
```
- **Recomendación:** Usar comparación con `>=`:
```solidity
require(address(this).balance >= goal, "Goal not reached");
```

#### [MEDIO] M-08-01 — Condición de reembolso inconsistente con `claimRefund`
- **Línea:** 58
- **Descripción:** `claimRefund` comprueba `address(this).balance < goal`. Si alguien envió ETH extra (por `selfdestruct`), el balance puede ser ≥ goal aunque la campaña haya fracasado legítimamente (nadie contribuyó suficiente). Los aportantes quedarían sin poder reclamar su reembolso. Además, si `releaseScholarship` ya se ejecutó y el contrato está vacío, `balance < goal` sería `true` pero `released` ya sería `true`, por lo que el require anterior lo evita, aunque el orden de comprobaciones puede confundir.
- **Recomendación:** Eliminar la dependencia del balance en tiempo de ejecución. Usar una variable booleana `goalReached` fijada en el momento del cierre (deadline), independiente del balance actual.

---

## Contrato 09 — `GroupGiftRefunds`

### Descripción
Regalo colectivo. Varios miembros aportan una cantidad fija; el owner envía el regalo o cancela y devuelve los fondos.

### Hallazgos

#### [CRÍTICO] C-09-01 — Reentrancy / DoS en `refundAll`
- **Líneas:** 71–85
- **Descripción:** La función `refundAll` itera sobre todos los miembros y, para cada uno, llama a `payable(member).call{value: amount}("")`. Si cualquier destinatario es un contrato malicioso que revierte en su función `receive()`, la llamada `require(ok, "Refund failed")` hará que **toda la transacción revierta**, bloqueando para siempre los reembolsos de los demás miembros legítimos (Denial of Service). Además, aunque el estado `contributions[member] = 0` se actualiza antes de la transferencia (bien), un contrato reentrante podría ejecutar otras funciones del contrato durante la llamada.
- **Código vulnerable:**
```solidity
(bool ok, ) = payable(member).call{value: amount}("");
require(ok, "Refund failed"); // ← un miembro malicioso bloquea a todos
```
- **Recomendación:** No revertir si una transferencia individual falla. Registrar los fallos y permitir reclamaciones individuales (patrón *pull-over-push*):
```solidity
// Mejor: eliminar refundAll y dejar que cada miembro reclame individualmente
function claimRefund() external {
    require(cancelled, "Not cancelled");
    uint256 amount = contributions[msg.sender];
    require(amount > 0, "Nothing to refund");
    contributions[msg.sender] = 0;
    (bool ok, ) = payable(msg.sender).call{value: amount}("");
    require(ok, "Refund failed");
}
```

#### [ALTO] A-09-01 — Ausencia de verificación de miembro en `join`
- **Líneas:** 38–47
- **Descripción:** Aunque `joined[msg.sender]` previene que un miembro se una dos veces, el array `members` y el mapping `contributions` se actualizan sin ningún límite. Con suficientes miembros, `refundAll` puede exceder el límite de gas del bloque, haciendo el contrato inoperable incluso en escenarios legítimos (DoS por gas exhaustion).
- **Recomendación:** Establecer un `maxMembers` y verificar que no se excede en `join`. Reforzar con el patrón pull-payment mencionado arriba.

---

## Contrato 10 — `TeamWallet`

### Descripción
Wallet de equipo. El owner aprueba proveedores y les puede pagar.

### Hallazgos

#### [ALTO] A-10-01 — Función `_executePayment` marcada como `public`
- **Línea:** 51
- **Descripción:** La función interna `_executePayment` —que transfiere ETH— está declarada como `public` en lugar de `internal` o `private`. **Cualquier dirección externa puede llamarla directamente**, saltándose todas las comprobaciones de `paySupplier` (owner, proveedor aprobado, balance suficiente). Un atacante puede transferir fondos a cualquier dirección suministrando como parámetros (`supplier = attacker_address`, `amount = balance`).
- **Código vulnerable:**
```solidity
function _executePayment(address payable supplier, uint256 amount) public { // ← debería ser internal
    paymentCount += 1;
    (bool ok, ) = supplier.call{value: amount}("");
    require(ok, "Payment failed");
}
```
- **Recomendación:** Cambiar la visibilidad a `internal`:
```solidity
function _executePayment(address payable supplier, uint256 amount) internal {
```

#### [BAJO] B-10-01 — Sin eventos en operaciones de pago
- **Descripción:** `approveSupplier`, `removeSupplier` y `paySupplier` no emiten eventos, lo que impide auditar el flujo de fondos on-chain.
- **Recomendación:** Emitir `SupplierApproved`, `SupplierRemoved`, `PaymentExecuted(supplier, amount)`.

---

## Tabla Consolidada de Hallazgos

| ID | Severidad | Contrato | Función afectada | Tipo de vulnerabilidad |
|---|---|---|---|---|
| C-06-01 | 🔴 Crítico | ProjectEscrow | `cancelSupport` | Reentrancy |
| C-07-01 | 🔴 Crítico | LoyaltyGiftShop | `redeemGift` | Integer Underflow (`unchecked`) |
| C-09-01 | 🔴 Crítico | GroupGiftRefunds | `refundAll` | DoS / Reentrancy |
| A-05-01 | 🟠 Alto | OfficeTreasury | `onlyOwner` modifier | `tx.origin` phishing |
| A-08-01 | 🟠 Alto | ScholarshipFund | `releaseScholarship` | Balance exacto bloqueable |
| A-09-01 | 🟠 Alto | GroupGiftRefunds | `join` / `refundAll` | DoS por gas exhaustion |
| A-10-01 | 🟠 Alto | TeamWallet | `_executePayment` | Visibilidad incorrecta (`public`) |
| M-04-01 | 🟡 Medio | RefundManager | `processRefund` | Fallo silencioso en transferencia |
| M-05-01 | 🟡 Medio | OfficeTreasury | `setDailyLimit` | Control de acceso insuficiente |
| M-08-01 | 🟡 Medio | ScholarshipFund | `claimRefund` | Lógica dependiente del balance |
| B-04-01 | 🟢 Bajo | RefundManager | — | Sin función de rescate |
| B-05-01 | 🟢 Bajo | OfficeTreasury | `changeOwner` | Ausencia de eventos |
| B-06-01 | 🟢 Bajo | ProjectEscrow | Varias | Ausencia de eventos |
| B-10-01 | 🟢 Bajo | TeamWallet | Varias | Ausencia de eventos |

---

## Patrones de Vulnerabilidad Recurrentes

### 1. Reentrancy (CEI violado)
Afecta a `ProjectEscrow` (crítico) y `GroupGiftRefunds` (crítico). El patrón correcto es:
1. **Checks** — validaciones
2. **Effects** — actualizar estado
3. **Interactions** — llamadas externas / transferencias

### 2. Uso de `tx.origin`
Afecta a `OfficeTreasury`. Nunca usar `tx.origin` para autorización; siempre `msg.sender`.

### 3. Pull-over-Push
Bucles que transfieren ETH a múltiples destinatarios son peligrosos. El patrón correcto es que **cada usuario retire su propio saldo individualmente**.

### 4. Visibilidad de funciones
Funciones internas (`_*`) deben declararse `internal` o `private`, nunca `public`.

### 5. Aritmética sin protección (`unchecked`)
El bloque `unchecked` debe usarse únicamente cuando se ha demostrado que no puede ocurrir overflow/underflow. Nunca para operaciones sobre entradas de usuario.

---

## Recomendaciones Generales

1. **Usar OpenZeppelin:** Importar `ReentrancyGuard`, `Ownable`, `SafeERC20` según aplique.
2. **Emitir eventos en toda operación de estado crítica:** pagos, cambios de owner, aprobaciones.
3. **Evitar `tx.origin`:** Siempre autenticar con `msg.sender`.
4. **Patrón pull-payment para reembolsos masivos:** Nunca iterar sobre arrays para transferir ETH.
5. **No comparar balance exacto:** Usar `>=` en lugar de `==` para comparaciones con `address(this).balance`.
6. **Revisar visibilidad de todas las funciones:** Especialmente las prefijadas con `_`.
7. **Tests de fuzzing y análisis estático:** Usar herramientas como Slither, Mythril o Echidna antes del despliegue.

---

*Informe generado el 2026-03-29 · Análisis estático manual · Solo con fines educativos*
