// SPDX-License-Identifier: GPL-2.0-only
/*
 * omen_boco_s5_quirk.c - S5 dGPU power-off fix for HP OMEN 16-c0xxx
 *
 * This module follows the standard Linux PCI/ACPI model and does not
 * hardcode ACPI paths such as \_SB.PCI0.GPP0 or M237._OFF:
 *
 *   1. Matches the HP motherboard via DMI (DMI_SYS_VENDOR="HP", DMI_BOARD_NAME="8902").
 *   2. Dynamically locates the discrete AMD GPU (PCI_VENDOR_ID_ATI, display class)
 *      whose PCIe root port supports ACPI D3cold via _PR3 (pci_pr3_present()).
 *   3. At SYS_OFF_MODE_POWER_OFF_PREPARE (after device_shutdown / amdgpu_pci_shutdown,
 *      before acpi_power_off_prepare / _PTS(5)), transitions the dGPU endpoints to
 *      D3hot and the upstream bridges to D3cold using standard PCI PM calls only.
 */

#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/pci.h>
#include <linux/pm_wakeup.h>
#include <linux/reboot.h>

static bool force;
module_param(force, bool, 0444);
MODULE_PARM_DESC(force, "Load even if DMI does not match HP board 8902");

static struct sys_off_handler *quirk_sys_off;

static const struct dmi_system_id hp_omen_boco_dmi_table[] __initconst = {
	{
		.ident = "HP OMEN 16-c0xxx (board 8902)",
		.matches = {
			DMI_MATCH(DMI_SYS_VENDOR, "HP"),
			DMI_MATCH(DMI_BOARD_NAME, "8902"),
		},
	},
	{ }
};
MODULE_DEVICE_TABLE(dmi, hp_omen_boco_dmi_table);

static struct pci_dev *omen_find_boco_root_port(void)
{
	struct pci_dev *gpu = NULL;
	struct pci_dev *root = NULL;

	while ((gpu = pci_get_device(PCI_VENDOR_ID_ATI, PCI_ANY_ID, gpu)) != NULL) {
		struct pci_dev *rp;

		if ((gpu->class >> 16) != PCI_BASE_CLASS_DISPLAY) {
			pci_dev_put(gpu);
			continue;
		}

		rp = pcie_find_root_port(gpu);
		if (!rp) {
			pci_dev_put(gpu);
			continue;
		}

		/*
		 * Only discrete BOCO GPUs sit behind a root port advertising _PR3
		 * for D3cold; the integrated Cezanne GPU root port has no _PR3.
		 */
		if (pci_pr3_present(rp)) {
			root = pci_dev_get(rp);
			pci_dev_put(gpu);
			break;
		}

		pci_dev_put(gpu);
	}

	return root;
}

static void omen_power_down_subtree(struct pci_dev *pdev)
{
	struct pci_dev *child;
	int ret;

	if (!pdev)
		return;

	if (pdev->subordinate) {
		list_for_each_entry(child, &pdev->subordinate->devices, bus_list)
			omen_power_down_subtree(child);
	}

	device_set_wakeup_enable(&pdev->dev, false);
	pci_enable_wake(pdev, PCI_D3hot, false);
	pci_enable_wake(pdev, PCI_D3cold, false);

	if (pci_is_bridge(pdev)) {
		pci_d3cold_enable(pdev);
		pdev->bridge_d3 = true;

		if (pdev->current_state < PCI_D3hot)
			pci_set_power_state(pdev, PCI_D3hot);

		ret = pci_set_power_state(pdev, PCI_D3cold);
		pr_info("%s: bridge -> D3cold (ret=%d, pci=%s)\n",
			pci_name(pdev), ret, pci_power_name(pdev->current_state));
	} else if (pdev->current_state < PCI_D3hot) {
		ret = pci_set_power_state(pdev, PCI_D3hot);
		pr_info("%s: endpoint -> D3hot (ret=%d, pci=%s)\n",
			pci_name(pdev), ret, pci_power_name(pdev->current_state));
	}
}

static int omen_boco_s5_prepare(struct sys_off_data *data)
{
	struct pci_dev *root;
	struct acpi_device *adev;

	root = omen_find_boco_root_port();
	if (!root)
		return NOTIFY_DONE;

	adev = ACPI_COMPANION(&root->dev);
	pr_info("S5 prepare start: root=%s pci=%s acpi_power=%d\n",
		pci_name(root), pci_power_name(root->current_state),
		adev ? adev->power.state : -1);

	omen_power_down_subtree(root);

	pr_info("S5 prepare done:  root=%s pci=%s acpi_power=%d (expected %d=D3cold)\n",
		pci_name(root), pci_power_name(root->current_state),
		adev ? adev->power.state : -1, ACPI_STATE_D3_COLD);

	pci_dev_put(root);
	return NOTIFY_DONE;
}

static int __init omen_boco_s5_quirk_init(void)
{
	struct pci_dev *root;

	if (acpi_disabled)
		return -ENODEV;

	if (!force && !dmi_check_system(hp_omen_boco_dmi_table))
		return -ENODEV;

	root = omen_find_boco_root_port();
	if (!root) {
		pr_err("No AMD BOCO GPU with _PR3 root port found\n");
		return -ENODEV;
	}

	quirk_sys_off = register_sys_off_handler(SYS_OFF_MODE_POWER_OFF_PREPARE,
						 SYS_OFF_PRIO_FIRMWARE + 1,
						 omen_boco_s5_prepare, NULL);
	if (IS_ERR(quirk_sys_off)) {
		int err = PTR_ERR(quirk_sys_off);

		quirk_sys_off = NULL;
		pci_dev_put(root);
		return err;
	}

	pr_info("Loaded S5 power-off fix for root port %s\n",
		pci_name(root));
	pci_dev_put(root);
	return 0;
}

static void __exit omen_boco_s5_quirk_exit(void)
{
	unregister_sys_off_handler(quirk_sys_off);
}

module_init(omen_boco_s5_quirk_init);
module_exit(omen_boco_s5_quirk_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Álvaro Martín");
MODULE_DESCRIPTION("HP OMEN 16-c0xxx (board 8902) S5 dGPU power-off fix");
MODULE_VERSION("0.1.0");
