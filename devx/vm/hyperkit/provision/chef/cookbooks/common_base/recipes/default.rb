# apt's package lists, refreshed when apt's last successful update is over a day old. It comes
# first in the run list, so that every package is installed from fresh lists.
apt_update 'refresh the package lists' do
  frequency 86_400
  action :periodic
end
