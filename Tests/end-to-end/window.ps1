# A text box that takes the keyboard focus and writes its contents to a file on every change.
param([string]$File)
Add-Type -AssemblyName System.Windows.Forms
$form = New-Object Windows.Forms.Form -Property @{ Text = 'target'; TopMost = $true }
$box = New-Object Windows.Forms.TextBox -Property @{ Multiline = $true; Dock = 'Fill' }
$form.Controls.Add($box)
$box.Add_TextChanged({ [IO.File]::WriteAllText($File, $box.Text) })
$form.Add_Shown({ $form.Activate(); $box.Focus(); [IO.File]::WriteAllText($File, '') })
[Windows.Forms.Application]::Run($form)
