// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/04_RefundManager.sol";

// Contrato receptor que rechaza ETH para simular fallo silencioso
contract RejectEther {
    receive() external payable {
        revert("I reject ETH");
    }
}

contract Test04_RefundManager is Test {
    RefundManager public refundManager;
    RejectEther public rejecter;

    function setUp() public {
        refundManager = new RefundManager();
        rejecter = new RejectEther();

        // Fondear el contrato
        vm.deal(address(this), 2 ether);
        refundManager.fund{value: 1 ether}();

        // Configurar reembolso para el rejecter
        refundManager.setRefund(address(rejecter), 0.5 ether);
    }

    /// @notice M-04-01: Si la transferencia falla, el usuario queda marcado como
    ///         processed=true y approvedRefunds=0 sin haber recibido fondos.
    ///         Los fondos quedan atrapados en el contrato.
    function test_silentFailure_marksProcessedWithoutPayment() public {
        uint256 balanceBefore = address(refundManager).balance;

        // Ejecutar el reembolso — la transferencia FALLARÁ (rejecter rechaza ETH)
        // pero processed[rejecter] quedará en true y approvedRefunds = 0
        refundManager.processRefund(address(rejecter));

        // El usuario está marcado como procesado...
        assertTrue(
            refundManager.processed(address(rejecter)),
            "Deberia estar marcado como processed"
        );
        // ...pero no recibio fondos (totalPaid no aumentó)
        assertEq(refundManager.totalPaid(), 0, "totalPaid debe ser 0 (transferencia fallo)");

        // Los fondos siguen en el contrato — atrapados para siempre
        assertEq(
            address(refundManager).balance,
            balanceBefore,
            "Los fondos siguen atrapados en el contrato"
        );

        // No se puede reintentar: el reembolso fue eliminado
        assertEq(
            refundManager.approvedRefunds(address(rejecter)),
            0,
            "El reembolso fue borrado sin pagarse"
        );
    }

    /// @notice Confirmación del comportamiento correcto cuando la transferencia sí tiene éxito
    function test_processRefund_succeeds_normally() public {
        address user = makeAddr("user");
        refundManager.setRefund(user, 0.3 ether);

        uint256 userBefore = user.balance;
        refundManager.processRefund(user);

        assertEq(user.balance - userBefore, 0.3 ether, "Usuario recibio el reembolso");
        assertEq(refundManager.totalPaid(), 0.3 ether);
        assertTrue(refundManager.processed(user));
    }
}
