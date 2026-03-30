// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/09_GroupGiftRefunds.sol";

// Miembro malicioso que rechaza ETH en receive() para bloquear refundAll
contract MaliciousMember {
    GroupGiftRefunds public target;
    bool public shouldBlock;

    constructor(address _target) {
        target = GroupGiftRefunds(_target);
    }

    function setBlock(bool _block) external { shouldBlock = _block; }

    function joinCampaign() external payable {
        target.join{value: msg.value}();
    }

    receive() external payable {
        if (shouldBlock) {
            revert("I block refunds");
        }
    }
}

contract Test09_GroupGiftRefunds is Test {
    GroupGiftRefunds public campaign;
    address public owner;
    address public recipient;
    MaliciousMember public malicious;

    uint256 public constant CONTRIBUTION = 0.1 ether;

    function setUp() public {
        owner     = makeAddr("owner");
        recipient = makeAddr("recipient");

        vm.prank(owner);
        campaign = new GroupGiftRefunds(CONTRIBUTION, recipient);

        malicious = new MaliciousMember(address(campaign));
    }

    /// @notice C-09-01: Un miembro malicioso revierte en receive(), bloqueando
    ///         refundAll() para TODOS los miembros legítimos (DoS).
    function test_dos_refundAll_maliciousMemberBlocksEveryone() public {
        // Añadir miembros legítimos
        address alice = makeAddr("alice");
        address bob   = makeAddr("bob");
        vm.deal(alice, CONTRIBUTION);
        vm.deal(bob,   CONTRIBUTION);
        vm.deal(address(malicious), CONTRIBUTION);

        vm.prank(alice);
        campaign.join{value: CONTRIBUTION}();

        vm.prank(bob);
        campaign.join{value: CONTRIBUTION}();

        malicious.joinCampaign{value: CONTRIBUTION}();

        // El dueño cancela la campaña
        vm.prank(owner);
        campaign.cancelCampaign();

        // El miembro malicioso activa su bloqueo
        malicious.setBlock(true);

        // refundAll REVIERTE por el miembro malicioso — alice y bob pierden su dinero
        vm.prank(owner);
        vm.expectRevert("Refund failed");
        campaign.refundAll();

        emit log_named_uint("Alice balance tras DoS ", alice.balance);
        emit log_named_uint("Bob balance tras DoS   ", bob.balance);
        emit log_string("Alice y Bob no pueden recuperar sus fondos por el miembro malicioso");
    }

    /// @notice A-09-01: Sin límite de miembros, refundAll puede superar el gas limit.
    ///         Demostración: se registran muchos miembros y se verifica el gasto de gas.
    function test_dos_gasExhaustion_manyMembers() public {
        uint256 numMembers = 150;

        for (uint256 i = 0; i < numMembers; i++) {
            address member = address(uint160(0xBEEF + i));
            vm.deal(member, CONTRIBUTION);
            vm.prank(member);
            campaign.join{value: CONTRIBUTION}();
        }

        assertEq(campaign.memberCount(), numMembers);

        vm.prank(owner);
        campaign.cancelCampaign();

        // Medir gas de refundAll con muchos miembros
        uint256 gasBefore = gasleft();
        vm.prank(owner);
        campaign.refundAll();
        uint256 gasUsed = gasBefore - gasleft();

        emit log_named_uint("Miembros en la campana", numMembers);
        emit log_named_uint("Gas consumido por refundAll", gasUsed);
        emit log_string("Con miles de miembros, refundAll superaria el block gas limit");

        // Con 150 miembros ya se consume una cantidad significativa de gas
        assertGt(gasUsed, 500_000, "Con mas miembros supera facilmente el gas limit del bloque");
    }

    /// @notice Flujo normal: cancelación y devolución cuando todos los miembros son honestos
    function test_refundAll_normalFlow() public {
        address alice = makeAddr("alice");
        address bob   = makeAddr("bob");
        vm.deal(alice, CONTRIBUTION);
        vm.deal(bob,   CONTRIBUTION);

        vm.prank(alice);
        campaign.join{value: CONTRIBUTION}();
        vm.prank(bob);
        campaign.join{value: CONTRIBUTION}();

        vm.prank(owner);
        campaign.cancelCampaign();

        uint256 aliceBefore = alice.balance;
        uint256 bobBefore   = bob.balance;

        vm.prank(owner);
        campaign.refundAll();

        assertEq(alice.balance - aliceBefore, CONTRIBUTION);
        assertEq(bob.balance   - bobBefore,   CONTRIBUTION);
    }
}
